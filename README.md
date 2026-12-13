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

## Run locally

Requirements: Docker Desktop with Docker Compose.

```bash
docker compose up --build
```

- Catalog health: `http://localhost:8001/health`
- Catalog products: `http://localhost:8001/products`
- Orders health: `http://localhost:8002/health`

Create an order:

```bash
curl -X POST http://localhost:8002/orders \
  -H 'Content-Type: application/json' \
  -d '{"customer_id":"demo-user","product_id":"SKU-1001","quantity":2}'
```

## Deploy to EKS

Follow [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md). The deployment commands are explicit and opt-in: EKS, EC2 worker capacity, load balancers, NAT gateways, public IPv4 addresses, storage and data transfer may incur charges. Review the AWS Pricing Calculator and account budget before creating resources.

## Project contents

- `services/` — FastAPI microservices and Dockerfiles
- `k8s/` — Namespace, Deployments, Services, HPA and Ingress manifests
- `scripts/` — ECR build/push and EKS deploy helpers
- `docs/` — Architecture, AWS runbook and presentation speaker notes
- `.github/` — Basic Python CI validation

## Limitations

This is a classroom demo, not a production commerce platform. The product catalog is sample data and order records are stored in process memory, so they reset when a container restarts. No real payment processing is implemented. Production systems need persistent storage, authentication/authorization, secret management, TLS, network policies, durable messaging, stronger observability, image scanning and a hardened CI/CD pipeline.
