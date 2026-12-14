#!/usr/bin/env bash
set -Eeuo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-shopsphere-demo}"
AWS_REGION="${AWS_REGION:-ap-south-1}"
AWS_PROFILE="${AWS_PROFILE:-shopsphere}"
LBC_VERSION="3.6.3"
LBC_POLICY_NAME="AWSLoadBalancerControllerIAMPolicy"
LBC_POLICY_ARN=""

export AWS_PROFILE AWS_REGION

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Missing command: $1" >&2
    exit 1
  }
}

for cmd in aws eksctl kubectl curl; do need "$cmd"; done

echo "==> Checking AWS identity"
CALLER_ARN="$(aws sts get-caller-identity --query Arn --output text)"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
echo "Account: $ACCOUNT_ID"
echo "Identity: $CALLER_ARN"
case "$CALLER_ARN" in
  *:user/ShopSphereDeployer) ;;
  *)
    echo "Stop: expected IAM user ShopSphereDeployer, got: $CALLER_ARN" >&2
    exit 1
    ;;
esac

echo "==> Checking that both ECR images exist"
for repository in shopsphere-catalog shopsphere-orders shopsphere-frontend; do
  aws ecr describe-images \
    --region "$AWS_REGION" \
    --repository-name "$repository" \
    --image-ids imageTag=1.0.0 >/dev/null
  echo "  $repository:1.0.0 found"
done

PUBLIC_IP="$(curl -4 -fsS https://checkip.amazonaws.com | tr -d '\r\n')"
if [[ ! "$PUBLIC_IP" =~ ^[0-9.]+$ ]]; then
  echo "Could not determine your public IPv4 address." >&2
  exit 1
fi

CONFIG_FILE="shopsphere-cluster.yaml"
cat > "$CONFIG_FILE" <<EOF
apiVersion: eksctl.io/v1alpha5
kind: ClusterConfig
metadata:
  name: $CLUSTER_NAME
  region: $AWS_REGION
vpc:
  nat:
    gateway: Disable
  clusterEndpoints:
    publicAccess: true
    privateAccess: true
  publicAccessCIDRs:
    - $PUBLIC_IP/32
managedNodeGroups:
  - name: shopsphere-ng
    instanceType: t3.medium
    desiredCapacity: 2
    minSize: 2
    maxSize: 2
    volumeSize: 20
EOF

echo "==> Cluster configuration written to $CONFIG_FILE"
echo "    Kubernetes API public access restricted to $PUBLIC_IP/32"
echo "    NAT gateways disabled; managed nodes use the VPC public subnets."

if aws eks describe-cluster --name "$CLUSTER_NAME" --region "$AWS_REGION" >/dev/null 2>&1; then
  echo "==> EKS cluster $CLUSTER_NAME already exists; reusing it."
else
  echo "==> Creating EKS cluster and two managed t3.medium nodes"
  eksctl create cluster --config-file "$CONFIG_FILE"
fi

echo "==> Updating kubeconfig"
aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER_NAME"
kubectl get nodes
kubectl wait --for=condition=Ready nodes --all --timeout=15m

if ! command -v helm >/dev/null 2>&1; then
  echo "==> Installing Helm"
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
fi

echo "==> Enabling the cluster OIDC provider"
eksctl utils associate-iam-oidc-provider \
  --region "$AWS_REGION" \
  --cluster "$CLUSTER_NAME" \
  --approve

LBC_POLICY_ARN="arn:aws:iam::$ACCOUNT_ID:policy/$LBC_POLICY_NAME"
if aws iam get-policy --policy-arn "$LBC_POLICY_ARN" >/dev/null 2>&1; then
  echo "==> Reusing existing $LBC_POLICY_NAME"
else
  echo "==> Creating AWS Load Balancer Controller IAM policy v$LBC_VERSION"
  curl -fsSL \
    "https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v$LBC_VERSION/docs/install/iam_policy.json" \
    -o /tmp/shopsphere-lbc-iam-policy.json
  aws iam create-policy \
    --policy-name "$LBC_POLICY_NAME" \
    --policy-document file:///tmp/shopsphere-lbc-iam-policy.json >/dev/null
  rm -f /tmp/shopsphere-lbc-iam-policy.json
fi

echo "==> Creating controller IAM service account"
eksctl create iamserviceaccount \
  --cluster "$CLUSTER_NAME" \
  --region "$AWS_REGION" \
  --namespace kube-system \
  --name aws-load-balancer-controller \
  --attach-policy-arn "$LBC_POLICY_ARN" \
  --approve

echo "==> Installing AWS Load Balancer Controller"
helm repo add eks https://aws.github.io/eks-charts --force-update
helm repo update eks
helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
  --namespace kube-system \
  --set clusterName="$CLUSTER_NAME" \
  --set serviceAccount.create=false \
  --set serviceAccount.name=aws-load-balancer-controller \
  --version "$LBC_VERSION"

kubectl rollout status deployment/aws-load-balancer-controller \
  --namespace kube-system --timeout=10m

echo "==> Installing Metrics Server for Kubernetes HPA"
kubectl apply -f \
  https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
kubectl rollout status deployment/metrics-server \
  --namespace kube-system --timeout=10m

echo "==> Deploying ShopSphere Catalog and Orders"
sed -i 's/\r$//' scripts/deploy.sh
AWS_REGION="$AWS_REGION" \
EKS_CLUSTER_NAME="$CLUSTER_NAME" \
AWS_ACCOUNT_ID="$ACCOUNT_ID" \
bash scripts/deploy.sh

echo "==> Publishing public ALB Ingress"
kubectl apply -f k8s/ingress.yaml

echo "==> Waiting for the ALB hostname"
ALB_DNS=""
for attempt in $(seq 1 60); do
  ALB_DNS="$(kubectl get ingress shopsphere -n shopsphere \
    -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)"
  if [[ -n "$ALB_DNS" ]]; then break; fi
  sleep 10
done

if [[ -z "$ALB_DNS" ]]; then
  echo "Ingress has no ALB hostname yet. Inspect with:"
  echo "  kubectl describe ingress shopsphere -n shopsphere"
  exit 1
fi

echo "==> Waiting for Catalog API to respond through the ALB"
CATALOG_OK="false"
for attempt in $(seq 1 30); do
  if curl -fsS "http://$ALB_DNS/products" >/dev/null; then
    CATALOG_OK="true"
    break
  fi
  sleep 10
done

echo
echo "======================================================"
echo "ShopSphere deployment finished"
echo "Catalog API: http://$ALB_DNS/products"
echo "Catalog Swagger: http://$ALB_DNS/docs"
echo "Orders API route: http://$ALB_DNS/orders (POST a JSON order)"
echo "Ingress hostname: $ALB_DNS"
echo "======================================================"
echo
kubectl get deployments,pods,services,hpa,ingress -n shopsphere
if [[ "$CATALOG_OK" != "true" ]]; then
  echo "ALB is provisioned but Catalog did not respond yet. Check:"
  echo "  kubectl describe ingress shopsphere -n shopsphere"
  echo "  kubectl get pods -n shopsphere"
fi
