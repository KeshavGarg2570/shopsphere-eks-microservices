#!/usr/bin/env bash
set -Eeuo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-shopsphere-demo}"
AWS_REGION="${AWS_REGION:-ap-south-1}"
AWS_PROFILE="${AWS_PROFILE:-shopsphere}"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text --profile "$AWS_PROFILE")"
export AWS_PROFILE AWS_REGION

echo "This removes the ShopSphere EKS cluster and its Kubernetes load balancer."
echo "ECR repositories can optionally be removed at the end."
read -r -p "Type DELETE to continue: " answer
[[ "$answer" == "DELETE" ]] || { echo "Cancelled."; exit 0; }

if kubectl get ingress shopsphere -n shopsphere >/dev/null 2>&1; then
  echo "==> Deleting Ingress so AWS can remove its Application Load Balancer"
  kubectl delete ingress shopsphere -n shopsphere --wait=true --timeout=10m
fi

if kubectl get serviceaccount aws-load-balancer-controller -n kube-system >/dev/null 2>&1; then
  echo "==> Deleting controller IAM service account"
  eksctl delete iamserviceaccount \
    --cluster "$CLUSTER_NAME" \
    --region "$AWS_REGION" \
    --namespace kube-system \
    --name aws-load-balancer-controller \
    --wait
fi

echo "==> Deleting EKS cluster, node group and eksctl-managed VPC resources"
eksctl delete cluster --name "$CLUSTER_NAME" --region "$AWS_REGION" --wait

LBC_POLICY_ARN="arn:aws:iam::$ACCOUNT_ID:policy/AWSLoadBalancerControllerIAMPolicy"
if aws iam get-policy --policy-arn "$LBC_POLICY_ARN" >/dev/null 2>&1; then
  echo "==> Deleting AWS Load Balancer Controller policy"
  aws iam delete-policy --policy-arn "$LBC_POLICY_ARN"
fi

read -r -p "Also delete both ECR repositories and their images? [y/N] " delete_ecr
if [[ "$delete_ecr" =~ ^[Yy]$ ]]; then
  aws ecr delete-repository --repository-name shopsphere-catalog --region "$AWS_REGION" --force
  aws ecr delete-repository --repository-name shopsphere-orders --region "$AWS_REGION" --force
fi

echo
echo "Cleanup finished. Check the AWS Billing console for any remaining resources."
