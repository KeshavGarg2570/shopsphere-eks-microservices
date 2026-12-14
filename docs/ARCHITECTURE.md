# ShopSphere architecture

ShopSphere is a three-service e-commerce demo routed through one internet-facing AWS Application Load Balancer.

## Request flow

1. A shopper opens the storefront at `/`. The Ingress routes the request to the Nginx Frontend Service.
2. The frontend loads products from `GET /products`; the Ingress routes this path to the Catalog Service.
3. Checkout sends `POST /orders`; the Ingress routes this path to the Orders Service.
4. Order lookup uses `GET /orders/{order_id}` and is routed to Orders.
5. Catalog and Orders Services select healthy Pods. Kubernetes Deployments maintain the desired replicas and replace failed Pods.
6. Amazon ECR stores the three versioned container images; EKS worker nodes pull them to start Pods.
7. Metrics Server supplies CPU usage to the Horizontal Pod Autoscalers. Each API HPA can independently scale its Deployment from 2 to 6 replicas.
8. The AWS Load Balancer Controller watches the Ingress and configures ALB listeners and target groups.

## Architecture diagram

```mermaid
flowchart TB
  U[Shopper Browser] --> ALB[AWS Application Load Balancer]
  ALB --> ING[Kubernetes Ingress]
  ING -->|/| FS[Frontend Service]
  ING -->|/products| CS[Catalog Service]
  ING -->|/orders| OS[Orders Service]
  FS --> FP[Frontend Pods: 2]
  CS --> CP[Catalog Pods: 2 to 6]
  OS --> OP[Orders Pods: 2 to 6]
  ECR[Amazon ECR] --> FP
  ECR --> CP
  ECR --> OP
  HPA[Horizontal Pod Autoscaler] -. scales .-> CP
  HPA -. scales .-> OP
  MS[Metrics Server] -. CPU metrics .-> HPA
  K8S[Amazon EKS Control Plane] -. manages .-> FP
  K8S -. manages .-> CP
  K8S -. manages .-> OP
```

## Microservice responsibilities

- **Frontend:** Responsive storefront, live catalogue view, cart quantity controls, demo checkout and order lookup. Nginx serves static assets.
- **Catalog:** Sample product list and product lookup.
- **Orders:** Creates and retrieves demonstration orders. Order data is held in process memory and is not durable across Pod restarts.

## Networking notes

- The ALB is internet-facing.
- The Kubernetes API endpoint is restricted to the deployer's detected public IPv4 address.
- Kubernetes Services are ClusterIP resources; browser traffic reaches them through Ingress/ALB.
- The classroom cluster uses public subnets with NAT gateways disabled to avoid NAT Gateway charges. Do not treat this as a production network design.
- The ALB health-check path is `/health`; each service exposes a successful health endpoint.

## Reliability and scaling

- Readiness probes prevent traffic from reaching an unready Pod.
- Liveness probes allow Kubernetes to restart an unhealthy container.
- Deployments maintain replicas and replace deleted Pods.
- HPA targets 70% average CPU utilization with minimum 2 and maximum 6 replicas for Catalog and Orders. Scaling depends on metrics-server, CPU load and available node capacity.

## Monitoring limitation

Metrics Server supports resource metrics for HPA. CloudWatch Container Insights/control-plane logging is a separate configuration and must be enabled before claiming centralized dashboards, log collection or alarm coverage.
