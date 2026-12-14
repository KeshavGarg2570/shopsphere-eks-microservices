# ShopSphere — Microservices on Amazon EKS

ShopSphere is a classroom e-commerce demonstrator with a responsive storefront and independently deployable Catalog and Orders APIs. Docker packages each service, Amazon ECR stores the images, and Amazon EKS runs the workloads on Kubernetes.

## Architecture

- **Frontend** — Nginx-served responsive storefront, cart, order placement and order lookup.
- **Catalog API** — returns the sample product catalogue.
- **Orders API** — creates and retrieves demo orders.
- **Amazon ECR** — stores the three container images.
- **Amazon EKS** — runs Kubernetes Deployments, Services, readiness/liveness probes and HPAs.
- **AWS Load Balancer Controller + ALB Ingress** — routes / to the frontend, /products to Catalog and /orders to Orders.
- **Metrics Server** — supplies CPU metrics for HPA.

## Run locally

Requirements: Docker Desktop with Docker Compose.

```bash
docker compose up --build -d
```

Open the storefront at **http://localhost:8080**. Nginx proxies the API routes to the Catalog and Orders containers. Direct API docs are available at http://localhost:8001/docs and http://localhost:8002/docs.

Stop local containers:

```bash
docker compose down
```

## Demo features

- Live products loaded from the Catalog API.
- Category filters and price sorting.
- Add-to-bag, quantity changes and subtotal calculation.
- Demo checkout posts orders to the Orders API (no payment is collected).
- Order lookup by order ID.
- API health and Swagger documentation.

## Deploy to Amazon EKS

After AWS authentication and ECR/EKS permissions are configured:

```bash
export AWS_PROFILE=shopsphere
export AWS_REGION=ap-south-1
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
bash scripts/build-and-push.sh
./scripts/deploy-eks.sh
```

The classroom deployment script creates/reuses the EKS cluster, configures the AWS Load Balancer Controller and Metrics Server, deploys the three services and publishes an ALB Ingress. The Kubernetes API endpoint is restricted to the public IP detected by the script. Review AWS charges while resources are running.

After the demonstration, remove the cluster and load balancer:

```bash
./scripts/cleanup-eks.sh
```

The cleanup script asks for explicit confirmation. ECR images can be retained for future demonstrations.

## Kubernetes checks

```bash
kubectl get nodes
kubectl get deployments,pods,services,hpa,ingress -n shopsphere
```

## Project structure

- `frontend/` — storefront HTML, CSS, JavaScript, Nginx config and Dockerfile
- `services/catalog/` — Catalog FastAPI service
- `services/orders/` — Orders FastAPI service
- `k8s/` — Namespace, Deployments, Services, HPA and Ingress
- `scripts/` — image publishing, EKS deploy and cleanup
- `docs/` — architecture, deployment runbook, presentation and viva notes
- `docs/CI_CD_SECURITY_COST_VIVA.md` — detailed CI/CD, security and cost-optimization implementation status, future plan and viva answers
- `tests/` — API tests
- `.github/workflows/` — GitHub Actions validation

## Demo limitations

This is a classroom prototype, not a production commerce platform. Products are sample data; Orders are held in process memory and reset when an Orders Pod restarts. Checkout is a demo API call only: no payment is collected. Production use would require persistent order storage, authentication, TLS, secret management, network policies, image scanning, durable workflows and a hardened CI/CD pipeline.
