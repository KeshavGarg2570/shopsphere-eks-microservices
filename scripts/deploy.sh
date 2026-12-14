#!/usr/bin/env bash
set -euo pipefail
: "${AWS_REGION:?Set AWS_REGION}"
: "${EKS_CLUSTER_NAME:?Set EKS_CLUSTER_NAME}"
: "${AWS_ACCOUNT_ID:?Set AWS_ACCOUNT_ID}"
REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
aws eks update-kubeconfig --region "$AWS_REGION" --name "$EKS_CLUSTER_NAME"
sed -i.bak "s|REPLACE_WITH_ACCOUNT.dkr.ecr.REGION.amazonaws.com|$REGISTRY|g" k8s/catalog.yaml k8s/orders.yaml k8s/frontend.yaml
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/catalog.yaml
kubectl apply -f k8s/orders.yaml
kubectl apply -f k8s/frontend.yaml
kubectl apply -f k8s/autoscaling.yaml
kubectl rollout status deployment/catalog -n shopsphere --timeout=180s
kubectl rollout status deployment/orders -n shopsphere --timeout=180s
kubectl rollout status deployment/frontend -n shopsphere --timeout=180s
