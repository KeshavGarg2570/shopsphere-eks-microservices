# ShopSphere architecture

1. Shopper requests /products or /orders through an internet-facing AWS Application Load Balancer.
2. AWS Load Balancer Controller watches Kubernetes Ingress and configures ALB routing.
3. Ingress sends requests to the Catalog or Orders ClusterIP Service.
4. Each Service selects healthy Pods using labels.
5. Deployments maintain desired replicas and recreate failed Pods.
6. Horizontal Pod Autoscalers adjust replicas when CPU utilization changes, provided metrics-server and cluster capacity are available.
7. Amazon ECR stores container images.
8. CloudWatch Container Insights can collect cluster and workload logs/metrics.

```mermaid
flowchart TB
  C[Shopper / Browser] --> ALB[AWS Application Load Balancer]
  ALB --> ING[Kubernetes Ingress]
  ING --> CS[Catalog Service]
  ING --> OS[Orders Service]
  CS --> CP[Catalog Pods: 2 to 6]
  OS --> OP[Orders Pods: 2 to 6]
  ECR[Amazon ECR] --> CP
  ECR --> OP
  HPA[Horizontal Pod Autoscaler] -. scales .-> CP
  HPA -. scales .-> OP
  CW[CloudWatch Container Insights] -. observes .-> CP
  CW -. observes .-> OP
```

**Important:** ALB routing requires AWS Load Balancer Controller, its IAM permissions, and correctly tagged subnets. HPA requires a working resource metrics API (commonly metrics-server) and enough worker-node capacity.
