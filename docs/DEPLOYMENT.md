# AWS EKS deployment runbook

This repository does not provision AWS resources automatically. EKS cluster control plane, EC2 worker capacity, load balancers, NAT gateways, public IPv4 addresses, ECR storage and data transfer can incur charges. Review the current AWS Pricing Calculator and account budget before creating resources.

## Prerequisites
- AWS CLI v2 configured with a least-privilege IAM identity (never use root credentials).
- Docker, kubectl and eksctl installed.
- AWS region selected by the account owner.
- Permissions for EKS, EC2/VPC, IAM and ECR.

## 1. Verify identity and region
```bash
aws sts get-caller-identity
aws configure get region
```
Do not paste credentials, session tokens or secret-bearing output into chat.

## 2. Set account variables
```bash
export AWS_REGION=ap-south-1
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
```
Confirm regional EKS version and instance-type availability before proceeding.

## 3. Build and push images to ECR
```bash
bash scripts/build-and-push.sh
```
The script creates two private ECR repositories if missing, then pushes the catalog and orders images.

## 4. Create a small demo EKS cluster
Choose a supported Kubernetes version and node type after reviewing costs. Example only:
```bash
eksctl create cluster --name shopsphere-demo --region "$AWS_REGION" --nodes 2 --node-type t3.medium
```
**This provisions billable infrastructure. Do not run before approving cost and cleanup.**

## 5. Install AWS Load Balancer Controller
Follow the current official AWS EKS guide. Configure the required IAM policy and service account for the cluster OIDC provider. Verify the controller is healthy before applying Ingress.

## 6. Deploy workloads
```bash
export EKS_CLUSTER_NAME=shopsphere-demo
bash scripts/deploy.sh
kubectl get deployments,pods,services,hpa -n shopsphere
```

## 7. Enable external routing
Only after controller and subnet prerequisites are satisfied:
```bash
kubectl apply -f k8s/ingress.yaml
kubectl get ingress -n shopsphere
```
Test the ALB address:
```bash
curl http://<ALB-DNS-NAME>/products
curl -X POST http://<ALB-DNS-NAME>/orders -H 'Content-Type: application/json' -d '{"customer_id":"demo","product_id":"SKU-1001","quantity":1}'
```

## 8. Demonstrate self-healing and HPA
```bash
kubectl get hpa -n shopsphere --watch
kubectl get pods -n shopsphere --watch
kubectl delete pod -n shopsphere -l app=catalog
kubectl get pods -n shopsphere
```
The Deployment controller replaces deleted Pods. HPA may not scale during short, low-traffic demos.

## 9. Clean up
For a disposable cluster created with the example eksctl command:
```bash
eksctl delete cluster --name shopsphere-demo --region "$AWS_REGION"
```
Delete ECR repositories only when no longer needed:
```bash
aws ecr delete-repository --repository-name shopsphere-catalog --region "$AWS_REGION" --force
aws ecr delete-repository --repository-name shopsphere-orders --region "$AWS_REGION" --force
```
Check the AWS Billing console for remaining resources. Cluster deletion may not remove every independently created resource.
