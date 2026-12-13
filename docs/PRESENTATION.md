# Presentation script — Microservice Deployment on Amazon EKS

## Slide 1 — Title
**Microservice Deployment on Amazon EKS** — Case study: ShopSphere e-commerce platform.

Speaker: “We designed an online shopping platform in which business capabilities are separated into independently deployable services and orchestrated using Kubernetes on Amazon EKS.”

## Slide 2 — Business problem
A monolithic application couples catalog and ordering. Traffic spikes or faulty releases can affect the whole application. Scaling one feature may require scaling the entire application.

## Slide 3 — Proposed solution
Decompose into Catalog and Orders microservices. Package each as a Docker image, store images in Amazon ECR, and run replicas in EKS.

## Slide 4 — Architecture
Shopper → Application Load Balancer → Kubernetes Ingress → Kubernetes Service → Pods. ECR stores images, Deployments maintain replicas, and HPA adjusts replica counts.

## Slide 5 — Microservices
Catalog serves product information. Orders accepts and retrieves orders. Each has its own source, Docker image, Deployment, Service and scaling policy.

## Slide 6 — Deployment pipeline
Build images → tag with ECR registry URI → push to ECR → configure kubectl → apply Kubernetes manifests → verify rollout status.

## Slide 7 — Scaling
Each service has its own HPA. Catalog can scale from 2 to 6 Pods independently of Orders. HPA needs metrics-server and sufficient node capacity.

## Slide 8 — Resilience and monitoring
Readiness and liveness probes help Kubernetes manage container health. Deployments replace failed Pods. CloudWatch Container Insights can collect telemetry when configured.

## Slide 9 — Benefits and limitations
Benefits: independent deployment, targeted scaling, fault isolation and repeatable releases. This prototype uses sample products and in-memory orders; it is not production-ready.

## Slide 10 — Conclusion
Amazon EKS provides a managed Kubernetes control plane to run containerized workloads. ShopSphere demonstrates container build, registry, orchestration, routing, scaling and monitoring.

## Suggested 3-minute live demo
1. Show local API endpoints or an ALB URL if AWS has been provisioned.
2. Run kubectl get deployments,pods,services -n shopsphere.
3. Run kubectl get hpa -n shopsphere.
4. Delete a Catalog Pod and show the Deployment recreating it.
5. Explain the independent scaling boundaries.
