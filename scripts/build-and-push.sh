#!/usr/bin/env bash
set -euo pipefail
: "${AWS_REGION:?Set AWS_REGION, e.g. ap-south-1}"
: "${AWS_ACCOUNT_ID:?Set AWS_ACCOUNT_ID}"
REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "$REGISTRY"

for service in catalog orders frontend; do
  aws ecr describe-repositories --repository-names "shopsphere-$service" --region "$AWS_REGION" >/dev/null 2>&1 || \
    aws ecr create-repository --repository-name "shopsphere-$service" --region "$AWS_REGION" >/dev/null

  if [[ "$service" == "frontend" ]]; then
    BUILD_CONTEXT="frontend"
  else
    BUILD_CONTEXT="services/$service"
  fi

  docker build -t "shopsphere-$service:1.0.0" "$BUILD_CONTEXT"
  docker tag "shopsphere-$service:1.0.0" "$REGISTRY/shopsphere-$service:1.0.0"
  docker push "$REGISTRY/shopsphere-$service:1.0.0"
done
