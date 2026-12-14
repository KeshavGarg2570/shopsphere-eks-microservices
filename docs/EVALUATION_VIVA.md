# Evaluation rubric and viva guide — ShopSphere on Amazon EKS

This document maps the 70-mark evaluation rubric to the current ShopSphere implementation. Read the **Implemented evidence** and **Gap / honest answer** notes before claiming a feature in a viva.

## Project summary

ShopSphere is an educational e-commerce demonstrator with three services:
- **Frontend:** Nginx-served storefront with catalogue display, cart, demo checkout and order lookup.
- **Catalog API:** returns sample products.
- **Orders API:** creates and retrieves demo orders.

The Catalog and Orders APIs were deployed to Amazon EKS, exposed through an internet-facing Application Load Balancer, and verified using live HTTP requests. The storefront source and Kubernetes manifests have been added to GitHub; deploy the frontend image and frontend Deployment before claiming the public storefront is live.

## 1. Problem understanding and architecture design — 8 marks

### Problem statement
A monolithic e-commerce application couples product catalogue and order processing. A traffic spike or release affecting one capability can affect the whole application. Scaling the entire application to handle load on only one feature wastes resources.

### Proposed solution
Split the business capabilities into independently deployable services:
- Catalog manages product information.
- Orders creates and retrieves orders.
- Frontend presents the shopping experience and calls the APIs.

Each service has its own container image, Kubernetes Deployment and Service. The ALB and Ingress route / to the frontend, /products and /docs to Catalog, and /orders to Orders (after the frontend manifest and updated Ingress have been applied).

### Architecture and networking
- AWS Region: ap-south-1 (Mumbai).
- EKS cluster: shopsphere-demo.
- eksctl created VPC networking across three Availability Zones, with public and private subnets.
- The demo configuration disables NAT Gateways and places worker nodes in public subnets; this reduces NAT cost but is not the recommended production network pattern.
- The Kubernetes API public endpoint is restricted to the deployer's detected public IPv4 /32; private endpoint access is enabled.
- An internet-facing ALB receives public HTTP traffic. AWS Load Balancer Controller watches Ingress and configures ALB routing.
- Kubernetes ClusterIP Services provide stable internal endpoints for Pods.

### HPA design decision
Catalog and Orders each have an HPA target of 70% average CPU utilization, minimum 2 replicas and maximum 6 replicas. Two starting replicas provide a basic availability buffer; independent HPAs allow the busy service to scale without automatically scaling the other. Scaling requires Metrics Server and sufficient worker-node capacity. A configured HPA does not prove that a scale-out event occurred.

### AWS Well-Architected mapping
- Operational excellence: version-controlled manifests, repeatable shell scripts and health checks; centralized operational dashboards are not yet configured.
- Security: dedicated IAM identity and restricted Kubernetes API CIDR; temporary AdministratorAccess was used for demo provisioning and must be removed. TLS and centralized secret management are not yet configured.
- Reliability: multiple replicas, readiness/liveness probes, Deployment reconciliation and HPA configuration.
- Performance efficiency: independent service scaling and CPU/memory requests and limits.
- Cost optimization: two small worker nodes, NAT disabled, short-lived demo and explicit cleanup script; a formal Pricing Calculator record and resource tags still need evidence.
- Sustainability: small, time-limited resources and cleanup reduce idle resource consumption; no sustainability metrics were collected.

**Viva answer:** “We separated Catalog and Orders so each service can be deployed and scaled independently. The public ALB routes requests through Kubernetes Ingress to ClusterIP Services and healthy Pods. Deployments keep the desired replicas, and separate HPAs can scale the APIs according to CPU.”

## 2. Correct implementation of AWS services — 12 marks

### Services used and their roles
- Amazon EKS: managed Kubernetes control plane for the cluster.
- Amazon EC2: two t3.medium worker nodes run the Pods.
- Amazon ECR: stores container images. The Catalog and Orders images tagged 1.0.0 were verified ACTIVE in ECR. The frontend image is a separate new image and must be built and pushed before the new storefront is available in EKS.
- Amazon VPC: network isolation, subnets and routing across three AZs.
- Application Load Balancer: public entry point for HTTP requests.
- AWS Load Balancer Controller: watches Kubernetes Ingress and configures the ALB.
- IAM: grants the deployer and Kubernetes controller permissions.
- CloudFormation: eksctl creates and manages CloudFormation stacks for EKS infrastructure.
- Kubernetes Metrics Server: supplies resource metrics to HPA.

### Integration flow
1. Build Docker images.
2. Tag and push images to ECR.
3. EKS worker nodes pull the images.
4. Kubernetes Deployments create Pods.
5. Services provide stable internal endpoints.
6. Ingress defines path routing; the AWS Load Balancer Controller reconciles the ALB.
7. The ALB forwards requests to healthy targets.

### Evidence already observed
- EKS cluster status: ACTIVE.
- Two worker nodes: Ready.
- Catalog Deployment: 2/2 available.
- Orders Deployment: 2/2 available.
- Catalog /products: HTTP 200.
- Catalog /docs: HTTP 200.
- Orders POST request: returned an order with status PLACED.
- ALB: active, DNS resolved, Ingress event showed SuccessfullyReconciled.

**Viva answer:** “ECR is our image registry, EKS is our Kubernetes control plane, EC2 provides worker capacity, and the ALB exposes the APIs. We verified the integration by retrieving products with HTTP 200 and creating an order that returned PLACED.”

## 3. Infrastructure as Code and automation — 10 marks

### What is implemented
- scripts/deploy-eks.sh generates shopsphere-cluster.yaml for eksctl and creates or reuses the EKS cluster.
- eksctl provisions AWS resources through CloudFormation stacks.
- k8s/namespace.yaml, catalog.yaml, orders.yaml, frontend.yaml, autoscaling.yaml and ingress.yaml describe Kubernetes resources declaratively.
- scripts/deploy.sh applies the manifests and waits for Deployment rollouts.
- scripts/cleanup-eks.sh provides a guarded cleanup process.

### Limitation
This project uses eksctl, CloudFormation generated by eksctl and Kubernetes YAML. It does **not** currently contain a Terraform module or Terraform state backend. The generated cluster configuration is a scripted demo configuration, not a fully parameterized multi-environment IaC module.

**Viva answer:** “We use declarative infrastructure through eksctl configuration, CloudFormation stacks and Kubernetes manifests. The scripts automate creation, deployment and cleanup. Terraform is not part of this version; it could be added for reusable modules and remote state management.”

## 4. CI/CD pipeline and deployment strategy — 10 marks

### CI currently implemented
.github/workflows/ci.yml runs on pushes to main and pull requests to main. It:
- sets up Python and Node.js,
- installs service and test dependencies,
- compiles Python source,
- checks frontend JavaScript syntax,
- runs pytest API tests.

The latest observed GitHub Actions validation run completed successfully.

### Deployment currently implemented
The image build/push and EKS deployment are invoked through shell scripts. This is a repeatable manual deployment workflow, not a commit-triggered continuous deployment pipeline.

### Not yet implemented
- GitHub Actions automatically building Docker images and pushing them to ECR.
- GitHub OIDC role assumption for pipeline deployment.
- Automated deployment to EKS on a successful release.
- Blue/green or canary rollout.
- Automated rollback after failed deployment.

**Viva answer:** “We have CI for source compilation, frontend syntax validation and API tests. Container publishing and EKS rollout are automated by scripts but are manually triggered. Full continuous deployment, blue/green rollout and automated rollback are planned improvements, not implemented claims.”

## 5. Security and DevSecOps practices — 8 marks

### Seven security design principles
1. **Strong identity foundation / least privilege:** use dedicated IAM identities and narrowly scoped permissions. The project authenticated as ShopSphereDeployer rather than using root credentials. However, AdministratorAccess was temporarily attached for rapid demo provisioning. This violates least privilege and must be detached after cleanup; do not claim least privilege was maintained throughout.
2. **Traceability:** monitor, alert and audit activity. CloudWatch control-plane logging, Container Insights dashboards and alarms were not enabled in the observed cluster output.
3. **Defense in depth:** use IAM, VPC boundaries, security groups, restricted Kubernetes API CIDR, ALB routing, Kubernetes probes and application validation. Pod NetworkPolicies and workload-level authentication are not configured.
4. **Automate security:** keep configuration and deployment scripts in Git, run CI validation and avoid manual configuration drift. Automated image vulnerability scanning and deployment policy checks are not configured.
5. **Protect data in transit and at rest:** production design should use HTTPS/TLS through ACM, encryption at rest for storage and registries, and KMS-managed keys where required. The current ALB demo endpoint uses HTTP, not HTTPS. Do not claim end-to-end TLS.
6. **Reduce direct human access:** use IAM-controlled deployment and automation instead of sharing root credentials or manually changing running containers.
7. **Prepare for security events:** maintain logs, alerts, incident runbooks, backups and recovery tests. These are future improvements for this prototype.

### Security controls present
- AWS CLI browser-based login under a dedicated IAM user, not root.
- The Kubernetes API endpoint was restricted to the deployer's detected public IP /32.
- The AWS Load Balancer Controller uses a dedicated IAM service account/policy through eksctl.
- ECR images are stored in private repositories.
- Kubernetes API Services are ClusterIP; public traffic reaches them through the ALB/Ingress.
- Readiness/liveness probes and resource limits are defined in workload manifests.

### Security gaps to disclose
- Temporary AdministratorAccess used for provisioning; remove it after cluster cleanup.
- No Secrets Manager or Parameter Store integration for application secrets.
- No verified KMS customer-managed key configuration for this workload.
- The live ALB uses HTTP rather than TLS.
- No configured NetworkPolicies, image scanning, CloudWatch alarms or security dashboard.
- Demo order data is in memory and contains no production-grade customer/payment handling.

**Viva answer:** “We use a dedicated IAM identity, restricted Kubernetes API access, private ECR repositories, a service account for the ALB controller, and Kubernetes health probes. This is a classroom demo, not a production-hardened system. Temporary broad provisioning access, HTTP-only ingress, missing secret management and missing image scanning are known gaps that we would fix before production.”

## 6. Monitoring, logging and reliability — 7 marks

### Implemented
- Readiness probes check whether a container is ready to receive traffic.
- Liveness probes allow Kubernetes to restart an unhealthy container.
- Deployments maintain the desired replica count and replace deleted Pods.
- Metrics Server was installed.
- Catalog and Orders HPAs target 70% CPU, with 2 minimum and 6 maximum replicas.
- kubectl get pods, kubectl get hpa and kubectl top pods provide live operational checks.

### Not yet implemented
- CloudWatch Container Insights dashboard.
- EKS control-plane log export to CloudWatch.
- CloudWatch alarms and notifications.
- A documented failure-injection/recovery test report.

**Viva answer:** “We monitor workload health using Kubernetes readiness and liveness probes. Deployments reconcile replica counts, and Metrics Server supplies CPU metrics for HPA. Centralized CloudWatch monitoring and alerting are not yet enabled.”

## 7. Cost awareness and resource hygiene — 3 marks

### Cost drivers
- EKS control plane.
- EC2 worker nodes.
- EBS worker volumes.
- Application Load Balancer and load-balancer capacity.
- Public IPv4 addresses, data transfer and ECR image storage.

### Cost controls used
- Two t3.medium worker nodes for a short classroom demo.
- NAT Gateway disabled.
- Resources are intended to run only for the demonstration.
- scripts/cleanup-eks.sh asks for explicit confirmation before deleting the demo environment.
- ECR repositories can be retained or removed separately.

### Evidence still needed
- Save a dated AWS Pricing Calculator estimate or actual Cost Explorer evidence.
- Add consistent project/environment/owner/expiry tags.
- Run cleanup and verify no ALB, EC2, EBS or other billable resources remain.

**Viva answer:** “We reduced demo cost by using two small worker nodes, disabling NAT Gateway and keeping the cluster short-lived. We use a cleanup script after the demonstration. A formal cost report and tagging evidence are still improvements.”

## 8. Documentation and version control — 5 marks

### Repository documentation
- README.md: project overview, services, architecture summary, local run and EKS deploy instructions.
- docs/ARCHITECTURE.md: request flow, microservices, networking, scaling and monitoring limitations.
- docs/DEPLOYMENT.md: AWS prerequisites, ECR, EKS, Ingress, validation and cleanup runbook.
- docs/LOCAL_DEMO.md: Docker Compose demo and API commands.
- docs/PRESENTATION.md: slide outline and short demo flow.
- docs/EVALUATION_VIVA.md: rubric mapping, evidence, honest gaps and viva answers.

### Version control
The project is hosted on GitHub with multiple commits on main. The CI workflow validates changes on pushes and pull requests. Collaborators should contribute using their own GitHub account, meaningful commits and reviewed pull requests.

**Viva answer:** “We maintain code, Kubernetes manifests, scripts and documentation in GitHub. The README is the entry point, while the docs folder contains architecture, deployment, local demo and presentation material. GitHub Actions validates source and API tests.”

## 9. Demonstration and viva — 7 marks

### Live evidence already observed
- EKS cluster ACTIVE.
- Two EC2 worker nodes READY.
- Catalog and Orders Deployments each 2/2.
- Four API Pods Running with zero restarts in the captured output.
- ALB was ACTIVE and its DNS resolved.
- Ingress successfully reconciled.
- Catalog /products returned HTTP 200.
- Catalog /docs returned HTTP 200.
- Orders POST returned an order with status PLACED.

### Frontend status
The storefront source, Dockerfile, Nginx configuration and Kubernetes manifest are in GitHub. Before claiming it is live on EKS, build/push shopsphere-frontend:1.0.0, apply k8s/frontend.yaml, update Ingress and verify the root URL in a browser.

### Suggested live demo sequence
1. Open the storefront only after the Frontend Deployment is confirmed Ready, or show the Catalog Swagger UI.
2. Call GET /products.
3. Call POST /orders and show the returned order ID and PLACED status.
4. Run kubectl get nodes.
5. Run kubectl get deployments,pods,services,hpa,ingress -n shopsphere.
6. Delete one Catalog Pod and show the Deployment creating a replacement.
7. Show HPA metrics; claim scale-out only if replicas actually increase.

**Viva answer:** “We demonstrate the live Catalog and Orders APIs through the ALB, show the running Kubernetes Pods and worker nodes, and demonstrate self-healing by deleting one Pod and observing its replacement. We distinguish configured autoscaling from a scale-out event actually observed.”

## Short viva questions

**Q: Why microservices instead of a monolith?**  
A: Catalog and Orders can be deployed and scaled independently, reducing coupling and limiting the impact of changes.

**Q: Why EKS?**  
A: EKS provides a managed Kubernetes control plane; AWS manages the control plane, while we manage workloads and worker capacity.

**Q: What is ECR?**  
A: A managed container registry where we store versioned Docker images for Kubernetes to pull.

**Q: What is an Ingress?**  
A: A Kubernetes API resource defining HTTP routing rules. The AWS Load Balancer Controller translates those rules into ALB configuration.

**Q: Deployment vs Service?**  
A: A Deployment maintains Pods and rollout state. A Service gives a stable network endpoint to a changing set of Pods.

**Q: What is HPA?**  
A: Horizontal Pod Autoscaler adjusts a Deployment's replica count from metrics such as CPU utilization.

**Q: What is self-healing?**  
A: Kubernetes controllers reconcile actual state with desired state. If a Pod is deleted, the Deployment/ReplicaSet creates a replacement.

**Q: Does this project have a database?**  
A: No persistent database is implemented. Catalog uses sample data and Orders stores records in process memory. Persistent storage is a production improvement.

**Q: Is full CI/CD implemented?**  
A: No. CI validation is implemented with GitHub Actions. Image publishing and Kubernetes rollout are script-driven and manually triggered. Automated CD is a future improvement.

**Q: Is it production-ready?**  
A: No. It is an educational prototype. Production requires TLS, persistent data storage, least-privilege IAM, secret management, network policies, image scanning, centralized observability, and a full release/rollback pipeline.
