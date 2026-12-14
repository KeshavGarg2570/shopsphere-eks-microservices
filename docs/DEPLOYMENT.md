# AWS EKS deployment runbook

This runbook describes the current ShopSphere classroom deployment. It uses eksctl, CloudFormation stacks created by eksctl, Amazon ECR and Kubernetes manifests. EKS control plane, EC2 worker nodes, EBS, ALB, public IPv4 addresses, ECR storage and data transfer can incur charges. Review AWS Pricing Calculator and account budgets before deploying.

## Prerequisites
- AWS CLI v2 authenticated with the dedicated ShopSphere deployer identity (do not use root credentials).
- Docker, kubectl, eksctl, curl and Helm.
- EKS, EC2/VPC, IAM, CloudFormation and ECR permissions for the temporary demo deployment.
- Repository cloned locally and scripts normalized to LF line endings.

## 1. Verify identity and region
    export AWS_PROFILE=shopsphere
    export AWS_REGION=ap-south-1
    aws sts get-caller-identity

Never paste passwords, authorization codes, session tokens or secret-bearing output into chat or GitHub.

## 2. Verify ECR images
    aws ecr describe-images --repository-name shopsphere-catalog --region "$AWS_REGION"
    aws ecr describe-images --repository-name shopsphere-orders --region "$AWS_REGION"

Catalog and Orders images tagged 1.0.0 were built and verified ACTIVE. The storefront is a separate image, shopsphere-frontend:1.0.0.

## 3. Build and push images
    export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    bash scripts/build-and-push.sh

The current build script builds and pushes Catalog, Orders and Frontend images. Use a temporary Docker config in WSL if the Windows credential helper fails, then remove that temporary config after pushing.

## 4. Create or reuse the EKS cluster
    chmod +x scripts/deploy-eks.sh scripts/deploy.sh scripts/cleanup-eks.sh
    ./scripts/deploy-eks.sh

The script generates shopsphere-cluster.yaml, restricts the public Kubernetes API endpoint to the deployer's detected public IPv4 /32, disables NAT Gateways and provisions a two-node t3.medium managed node group. eksctl creates CloudFormation stacks. The classroom worker nodes use public subnets; this is a cost-focused demo configuration, not a hardened production design.

The deployment script installs the AWS Load Balancer Controller and Metrics Server, deploys the services and applies ALB Ingress. The storefront ECR image and frontend manifest must be present for the frontend rollout to succeed.

## 5. Verify cluster and workloads
    aws eks describe-cluster --name shopsphere-demo --region "$AWS_REGION" --query 'cluster.status' --output text
    kubectl get nodes
    kubectl get deployments,pods,services,hpa,ingress -n shopsphere

Wait for worker nodes to be Ready and deployments to be fully available.

## 6. Test APIs through the ALB
    ALB_DNS=$(kubectl get ingress shopsphere -n shopsphere -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
    curl -i "http://$ALB_DNS/products"
    curl -I "http://$ALB_DNS/docs"
    curl -X POST "http://$ALB_DNS/orders" -H 'Content-Type: application/json' -d '{"customer_id":"demo-user","product_id":"SKU-1001","quantity":2}'

The Catalog API returned HTTP 200, the docs endpoint returned HTTP 200 and an Orders POST returned status PLACED. The current ALB demo endpoint uses HTTP; configure TLS and an ACM certificate before production use.

After the Frontend Deployment and Ingress update are applied, open http://$ALB_DNS/ to verify the storefront.

## 7. Reliability and scaling demo
    kubectl get hpa -n shopsphere
    kubectl top pods -n shopsphere
    kubectl get pods -n shopsphere

To demonstrate self-healing, delete one Catalog Pod and observe the Deployment creating a replacement:
    POD=$(kubectl get pods -n shopsphere -l app=catalog -o jsonpath='{.items[0].metadata.name}')
    kubectl delete pod "$POD" -n shopsphere
    kubectl get pods -n shopsphere --watch

HPA is configured with a 70% CPU target and 2–6 replicas for Catalog and Orders. HPA configuration alone does not prove that a scaling event occurred.

## 8. CI validation
GitHub Actions workflow .github/workflows/ci.yml runs on pushes and pull requests to main. It installs dependencies, compiles Python, checks frontend JavaScript syntax and runs pytest. Image build/push and EKS rollout are currently script-driven; full automated CD and blue/green rollback are not configured.

## 9. Cleanup after the demonstration
    ./scripts/cleanup-eks.sh

The cleanup script asks for explicit confirmation and deletes the demo Ingress/ALB and EKS cluster resources; it can optionally delete the two original ECR repositories. Since the frontend is a third ECR repository, remove it separately if desired:
    aws ecr delete-repository --repository-name shopsphere-frontend --region "$AWS_REGION" --force

Check EC2, EKS, ELB, EBS, VPC, NAT, public IP and Billing consoles for leftovers. Remove temporary AdministratorAccess from ShopSphereDeployer after cleanup and retain only appropriate least-privilege permissions.
