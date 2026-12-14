# ShopSphere — Microservices on Amazon EKS

An educational e-commerce demonstrator showing how independently deployable microservices can be packaged as Docker containers and orchestrated with Kubernetes on Amazon EKS.

## Architecture at a glance

- **Catalog API** — serves product information.
- **Orders API** — creates and retrieves demo orders.
- **Amazon ECR** — stores the container images.
- **Amazon EKS** — runs Kubernetes Deployments, Services and Pods.
- **AWS Application Load Balancer + Ingress** — routes external requests to the right microservice (requires AWS Load Balancer Controller).
- **HPA** — scales each microservice independently based on CPU utilization (requires metrics-server and sufficient node capacity).
- **CloudWatch Container Insights** — optional monitoring/logging integration.

## Run locally (Windows)

Requirements: Docker Desktop installed and running, with Docker Compose available. Open PowerShell in the repository folder and run:

```powershell
.\\scripts\\run-local.ps1
```

The script builds and starts both APIs, checks health endpoints, lists products and creates a demo order. Stop the containers with:

```powershell
.\\scripts\\stop-local.ps1
```

The equivalent manual command is `docker compose up --build`.

- Catalog health: `http://localhost:8001/health`
- Catalog products: `http://localhost:8001/products`
- Orders health: `http://localhost:8002/health`

Create an order:

```bash
curl -X POST http://localhost:8002/orders \
  -H 'Content-Type: application/json' \
  -d '{"customer_id":"demo-user","product_id":"SKU-1001","quantity":2}'
```

## Deploy to EKS (one-command classroom demo)

After ECR images are pushed and the AWS identity has EKS provisioning permissions, pull the latest repository and run:

```bash
chmod +x scripts/deploy-eks.sh scripts/cleanup-eks.sh
./scripts/deploy-eks.sh
```

The script creates a small EKS managed node group, installs the AWS Load Balancer Controller and Metrics Server, deploys both services, and creates a public ALB Ingress. The Kubernetes API endpoint is restricted to the public IP detected at deployment time. NAT gateways are disabled; the initial node group uses the created public subnets. Delete the cluster after the demo with `./scripts/cleanup-eks.sh`.

For details, see [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md). The deployment commands are explicit and opt-in: EKS, EC2 worker capacity, load balancers, NAT gateways, public IPv4 addresses, storage and data transfer may incur charges. Review the AWS Pricing Calculator and account budget before creating resources.

## Project contents

- `services/` — FastAPI microservices and Dockerfiles
- `k8s/` — Namespace, Deployments, Services, HPA and Ingress manifests
- `scripts/` — ECR build/push, EKS deploy and Windows local run helpers
- `docs/` — Architecture, AWS runbook and presentation speaker notes
- `tests/` — API tests run in GitHub Actions
- `.github/` — Basic Python CI validation

## Limitations

This is a classroom demo, not a production commerce platform. The product catalog is sample data and order records are stored in process memory, so they reset when a container restarts. No real payment processing is implemented. Production systems need persistent storage, authentication/authorization, secret management, TLS, network policies, durable messaging, stronger observability, image scanning and a hardened CI/CD pipeline.
