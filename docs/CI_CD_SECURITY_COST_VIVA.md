# ShopSphere — CI/CD, Security and Cost Optimization Viva Notes

This document explains three evaluation areas using the actual repository and observed deployment evidence. It deliberately separates **what exists now** from **what we would implement next**. Do not describe a future control as if it is already deployed.

---

## 1. CI/CD and deployment strategy — 10 marks

### 1.1 What CI/CD means

- **Continuous Integration (CI):** each code change is automatically checked by a pipeline. Typical checks include compilation, linting, unit/API tests and security scans.
- **Continuous Delivery:** after validation, a release artifact is built and kept ready for deployment; a person may approve production release.
- **Continuous Deployment:** every change that passes the required checks is automatically deployed to the target environment.

### 1.2 What ShopSphere currently implements

The active workflow is `.github/workflows/ci.yml`. It runs on pushes to `main` and pull requests targeting `main`. Its current steps are:

1. Check out the repository.
2. Set up Python 3.12 and Node.js 22.
3. Install Catalog, Orders and test dependencies.
4. Compile Python source using `python -m compileall -q services tests`.
5. Check frontend JavaScript syntax using `node --check frontend/app.js`.
6. Run API tests using `pytest -q`.

The repository also contains separate deployment scripts:

- `scripts/build-and-push.sh`: logs in to Amazon ECR, builds Catalog, Orders and Frontend Docker images, tags them as `1.0.0`, and pushes them to their ECR repositories.
- `scripts/deploy.sh`: updates kubeconfig, applies Kubernetes namespace and service manifests, applies HPA configuration, and waits for Deployments to roll out.
- `scripts/deploy-eks.sh`: provisions or reuses the EKS environment with eksctl, installs the AWS Load Balancer Controller and Metrics Server, invokes the deployment script, and applies Ingress.
- `scripts/cleanup-eks.sh`: asks for confirmation and removes the demo EKS environment and its Ingress/load balancer. ECR deletion is optional for the two original API repositories; the Frontend ECR repository is a separate repository and must be removed separately if desired.

**Observed implementation evidence:** GitHub Actions CI validation passed in the observed run. Docker/ECR publishing and EKS deployment are separate scripts that are manually started. Catalog and Orders were verified running on EKS and their public APIs were tested. The Frontend source, Dockerfile and manifest were added to the repository, but its EKS rollout must be checked before claiming the browser storefront is live.

Therefore, the accurate description is: **CI is automated; image publishing and deployment are script-automated but manually triggered. Full end-to-end automated CD is not yet implemented.**

### 1.3 Current ShopSphere delivery flow

```text
Developer
   |
   v
GitHub repository (main / pull request)
   |
   v
GitHub Actions — CI
   |-- Python compilation
   |-- Frontend JavaScript syntax check
   |-- Pytest API tests
   |
   v
Developer manually starts build-and-push.sh
   |
   v
Docker builds versioned service images
   |
   v
Amazon ECR (private repositories)
   |
   v
Developer manually starts deploy.sh / deploy-eks.sh
   |
   v
Amazon EKS — Kubernetes Deployments, Services, Pods, HPA
   |
   v
AWS Load Balancer Controller + Ingress + ALB
   |
   v
Application endpoints
```

### 1.4 How we would implement full CD in the future

A secure future pipeline could be:

1. A pull request triggers CI: tests, linting, dependency scanning and code-quality checks.
2. A merge to `main` triggers a release workflow.
3. GitHub Actions authenticates to AWS using **OpenID Connect (OIDC)** and assumes a narrowly scoped IAM role. This avoids storing permanent AWS access keys in GitHub secrets.
4. The workflow logs in to Amazon ECR and builds the three Docker images.
5. It tags each image with the immutable Git commit SHA (and optionally a human-readable release tag), rather than repeatedly overwriting `1.0.0`.
6. It pushes the images to the matching ECR repositories.
7. The workflow updates the EKS kubeconfig, updates the Deployment image references and waits for Kubernetes rollout health checks.
8. If rollout fails, the pipeline stops and runs a controlled rollback to a previously verified image/revision, then reports the result.
9. For production, use a protected GitHub Environment with an approval gate before deployment. Start with rolling updates; adopt canary or blue/green only when traffic shifting, health analysis and rollback are tested.

**OIDC setup at a high level:**

- Register GitHub's OIDC provider in AWS IAM: `token.actions.githubusercontent.com`.
- Create an IAM role whose trust policy is limited to this repository and the intended branch or GitHub Environment.
- Give that role only the permissions needed to push to the three ECR repositories, describe the target EKS cluster, and obtain Kubernetes deployment access.
- Configure EKS access entries / Kubernetes RBAC so the role can modify only the ShopSphere namespace where possible.
- In the workflow, grant `id-token: write` and `contents: read`, then use `aws-actions/configure-aws-credentials` with `role-to-assume`.
- Do not put AWS root credentials or long-lived IAM access keys in GitHub.

**Future architecture:**

```text
Git push / Pull Request
        |
        v
GitHub Actions CI
(tests + lint + security scans)
        |
        v
Merge to protected main
        |
        v
GitHub OIDC -> AWS IAM deployment role
        |
        v
Docker build (tag = Git SHA)
        |
        v
Amazon ECR (Frontend / Catalog / Orders)
        |
        v
Amazon EKS deployment
        |
        v
Rollout status + smoke tests
        |
        +---- success ---> release recorded
        |
        +---- failure ---> rollback + alert
```

### 1.5 Deployment strategy terms for viva

- **Rolling update:** replaces old Pods gradually with new Pods. Kubernetes Deployments use RollingUpdate by default unless configured otherwise. This is the standard rollout approach in our current Kubernetes Deployment manifests.
- **Blue/green:** run old and new versions in separate environments, validate the new one, then switch traffic. Not implemented in ShopSphere.
- **Canary:** send a small percentage of traffic to the new version, observe it, then increase traffic progressively. Not implemented in ShopSphere.
- **Rollback:** return to a previously working application version. Kubernetes supports `kubectl rollout undo`, but our pipeline does not currently perform an automated rollback. Reusable rollback also requires retaining immutable image tags.

Useful commands:

```bash
kubectl rollout status deployment/catalog -n shopsphere
kubectl rollout history deployment/catalog -n shopsphere
kubectl rollout undo deployment/catalog -n shopsphere
```

### CI/CD viva answer

> In ShopSphere, we implemented Continuous Integration using GitHub Actions. On pushes and pull requests to main, it installs the Python and Node dependencies, compiles the Python code, checks frontend JavaScript syntax and runs API tests with pytest. We also have scripts that build the Docker images, push them to Amazon ECR and apply Kubernetes manifests to Amazon EKS. These publishing and deployment scripts are manually triggered, so we currently have automated CI and repeatable scripted deployment, not fully automated end-to-end CD. As a future improvement, we would connect GitHub Actions to AWS using OIDC, use an IAM role with least privilege, tag images with the Git commit SHA, deploy to EKS, verify the rollout and automatically roll back on failure.

---

## 2. Security and DevSecOps — 8 marks

### 2.1 What security means in this project

Security protects identities, infrastructure, containers, application endpoints, configuration and data. DevSecOps means inserting security checks into the development and deployment lifecycle, rather than treating security as a final step.

### 2.2 Security controls evidenced in ShopSphere now

- **Dedicated AWS identity:** AWS CLI was authenticated as the IAM user `ShopSphereDeployer`, rather than using the root identity for routine CLI deployment.
- **Kubernetes API restriction:** the EKS public API endpoint was configured with the deployer's detected public IPv4 address as a `/32` allowed CIDR. Private endpoint access was also enabled.
- **Private image repositories:** Catalog and Orders images were stored in private Amazon ECR repositories.
- **Controller identity:** the AWS Load Balancer Controller was configured with a dedicated Kubernetes service account associated with an IAM policy through eksctl/OIDC.
- **Internal service exposure:** Catalog and Orders use Kubernetes ClusterIP Services; public HTTP traffic enters through the ALB/Ingress rather than directly exposing each Pod.
- **Workload controls:** Kubernetes manifests define readiness/liveness probes and CPU/memory requests and limits.

### 2.3 Important security gap — broad provisioning permissions

During rapid EKS provisioning, `AdministratorAccess` was temporarily attached to `ShopSphereDeployer`. This is broad account-wide permission and is **not** least privilege. Do not claim that least privilege was maintained throughout the demo.

After the demonstration and infrastructure cleanup:
1. Detach the temporary `AdministratorAccess` policy.
2. Review attached policies and access keys on the IAM user.
3. Retain only a narrowly scoped role/user permission set required for future tasks.
4. Prefer federated or short-lived role credentials for ongoing automation.
5. Never share AWS passwords, authorization codes, access keys or session tokens in chat, GitHub or documentation.

### 2.4 Security improvements we would implement before production

| Security area | Future implementation | AWS / Kubernetes mechanism |
|---|---|---|
| Least privilege | Separate human, CI/CD and controller identities; restrict actions and resources | AWS IAM roles and policies |
| GitHub authentication | Use short-lived OIDC role sessions; no long-lived AWS keys in GitHub | GitHub OIDC + AWS IAM |
| Kubernetes authorization | Restrict CI role to the ShopSphere namespace and required resources | EKS access entries / Kubernetes RBAC |
| Application secrets | Store DB passwords/API secrets centrally and grant only the required workload access | AWS Secrets Manager or Systems Manager Parameter Store SecureString |
| Encryption at rest | Encrypt EBS volumes and sensitive data; use customer-managed keys if required | AWS KMS |
| Encryption in transit | Add HTTPS listener, ACM certificate and HTTP-to-HTTPS redirect | AWS Certificate Manager + ALB listener 443 |
| Network security | Keep worker nodes in private subnets; restrict security-group rules; limit Pod-to-Pod traffic | Amazon VPC, Security Groups, Kubernetes NetworkPolicy |
| Image security | Scan images and block critical vulnerabilities before deployment | Amazon ECR image scanning / Amazon Inspector |
| Audit and monitoring | Collect EKS control-plane and workload logs; alert on suspicious activity | AWS CloudTrail, Amazon CloudWatch, GuardDuty, Security Hub |
| Web protection | Add managed protections for common web exploits where appropriate | AWS WAF on ALB |

**Current limitations:** the observed public ALB used HTTP, not HTTPS. Application secrets were not integrated with Secrets Manager/Parameter Store. ECR/Inspector vulnerability scanning, Kubernetes NetworkPolicies, CloudWatch Container Insights/dashboards/alarms and GuardDuty/Security Hub monitoring were not verified as configured for this workload.

### 2.5 Explain the key security principles

1. **Least privilege:** give each user, role and service only the permissions needed for its task.
2. **Defense in depth:** use several layers of protection, such as IAM, VPC controls, security groups, TLS, container scanning and application validation.
3. **Encryption at rest:** protect stored data, for example with KMS-backed EBS encryption.
4. **Encryption in transit:** protect traffic between clients and services using TLS/HTTPS.
5. **Secrets management:** do not hard-code passwords or API keys; store and retrieve them through a secret-management service with restricted access.
6. **Traceability:** record and review activity through CloudTrail and application/platform logs.
7. **Secure software supply chain:** scan dependencies and container images, use immutable image tags and deploy only validated artifacts.
8. **Incident readiness:** define detection, containment, recovery and review procedures.

### Security viva answer

> We applied basic security controls through a dedicated IAM deployer identity, restricted public access to the EKS Kubernetes API endpoint, private ECR repositories and a dedicated IAM service account for the AWS Load Balancer Controller. Kubernetes Services keep the backend APIs internal, and our Pods have health probes and resource limits. One limitation is that we temporarily used AdministratorAccess during provisioning, so this is not a least-privilege production setup. Before production, we would remove broad access, use GitHub OIDC and scoped IAM roles, store secrets in Secrets Manager or Parameter Store, enable KMS-backed encryption, configure HTTPS using ACM, scan images with ECR/Inspector, restrict Pod networking and send logs to CloudWatch with security monitoring.

---

## 3. Cost awareness and resource hygiene — 3 marks

### 3.1 What cost optimization means

Cost optimization means delivering the required performance, availability and security while avoiding unnecessary resource usage and spending. It is an ongoing cycle: estimate, measure, review, right-size and remove unused resources.

### 3.2 What we actually did in ShopSphere

- Used a managed node group of **two EC2 t3.medium worker nodes**, with desired/minimum/maximum capacity fixed at two in the demo configuration.
- Configured **20 GB** worker-node volumes.
- Disabled NAT Gateways in the classroom cluster configuration to avoid NAT Gateway hourly and data-processing charges. This is a cost/security trade-off; the demo nodes use public subnets, which is not the recommended production pattern.
- Configured HPA for Catalog and Orders with two minimum and six maximum Pods, a 70% CPU target. HPA scales Pods, not EC2 worker nodes; no Cluster Autoscaler or Karpenter deployment was evidenced.
- Created `scripts/cleanup-eks.sh`, which asks the user to type `DELETE`, deletes the Ingress/ALB and EKS cluster, and offers optional deletion of the two original ECR repositories.
- The Frontend ECR repository is separate and must be deleted separately if no longer required.

### 3.3 What is not yet evidenced

- No saved AWS Pricing Calculator estimate was confirmed.
- No consistent resource-tagging policy was confirmed.
- No AWS Budgets alert or Cost Anomaly Detection configuration was confirmed.
- No verified Cost Explorer report was captured.
- Cleanup must still be run and checked in the AWS console; creating a cleanup script does not prove that all resources have already been deleted.

### 3.4 How we would optimize cost in the future

| Area | Future action | AWS service / tool |
|---|---|---|
| Cost estimate | Model EKS, EC2, EBS, ALB, public IPv4, ECR and data-transfer costs before deployment | AWS Pricing Calculator |
| Cost visibility | Review actual spend by service, date and tag | AWS Cost Explorer |
| Budgets | Set monthly/project budgets and notifications | AWS Budgets + Amazon SNS |
| Cost anomaly | Detect unexpected cost spikes | AWS Cost Anomaly Detection |
| Resource identification | Apply Project=ShopSphere, Environment=Demo, Owner and Expiry tags | AWS resource tags / Cost allocation tags |
| EC2 sizing | Use actual CPU/memory metrics to right-size node instance types | Amazon CloudWatch, AWS Compute Optimizer |
| Pod sizing | Tune CPU/memory requests and limits from observed usage | Kubernetes requests/limits; VPA recommendations where suitable |
| Node capacity | Add node-level scaling so unused EC2 nodes can be removed when Pods no longer need them | Karpenter or Cluster Autoscaler |
| Purchasing options | Consider Spot for interruptible stateless workloads and Savings Plans for predictable sustained usage | EC2 Spot / Savings Plans |
| Image storage | Expire obsolete ECR image tags while retaining releases needed for rollback | Amazon ECR lifecycle policies |
| Log storage | Set appropriate CloudWatch log retention | Amazon CloudWatch Logs |
| Demo resource lifecycle | Schedule short-lived environments and delete the cluster/load balancer after the demo | Deployment/cleanup automation |

**Important scaling distinction:** HPA controls the number of Pods. Karpenter or Cluster Autoscaler controls worker-node capacity. Using both appropriately can scale application replicas and the underlying compute capacity.

**Important production trade-off:** disabling NAT reduces one cost component, but placing worker nodes in public subnets is a security trade-off. For production, place nodes in private subnets and select a deliberate egress design, such as NAT or appropriate VPC endpoints, based on security, availability and cost requirements.

### 3.5 Cost viva answer

> We used a cost-conscious classroom configuration with two t3.medium worker nodes, 20 GB volumes and NAT Gateways disabled. We also prepared a cleanup script that deletes the EKS cluster and associated ALB after the demonstration. We understand that EKS, EC2, EBS, ALB, public IPv4, ECR and data transfer can all contribute to cost. A formal Pricing Calculator estimate, complete resource tagging, AWS Budgets alerts and Cost Explorer evidence are not yet implemented. As future improvements, we would right-size compute from CloudWatch metrics, use HPA for Pod counts, use Karpenter or Cluster Autoscaler for node counts, apply ECR lifecycle policies, configure budgets and delete unused demo infrastructure.

---

## 4. Useful viva questions

**Q: Is our project fully automated CI/CD?**  
A: No. CI validation is automated by GitHub Actions. Image publishing and EKS deployment use scripts that are manually triggered. Full commit-triggered CD is future work.

**Q: How would GitHub securely access AWS?**  
A: Configure GitHub OIDC as an IAM identity provider, create a role with a trust policy restricted to our repository and branch, and let the workflow assume that role for short-lived credentials. Avoid long-lived AWS access keys in GitHub secrets.

**Q: Why tag images with the Git SHA?**  
A: Each image tag identifies the exact source revision, improves traceability and allows us to deploy or roll back to a known artifact. Our current build script uses the fixed tag 1.0.0, which should be improved.

**Q: What is the difference between HPA and Karpenter?**  
A: HPA changes the number of application Pods. Karpenter provisions and removes EC2 worker nodes based on Pod scheduling requirements.

**Q: Did we implement Secrets Manager, KMS and TLS?**  
A: They are recommended future controls, but they were not verified as integrated in the current ShopSphere deployment. The ALB endpoint used HTTP.

**Q: Did we configure CloudWatch dashboards and alarms?**  
A: No. Kubernetes Metrics Server was installed for HPA, but Metrics Server is not the same as CloudWatch Container Insights or a CloudWatch dashboard.

**Q: Did we calculate the total project cost?**  
A: We identified the main cost components and made cost-conscious configuration choices, but we have not captured a formal Pricing Calculator estimate or verified final billing report.

**Q: How will you prevent old Docker images from increasing storage cost?**  
A: Use ECR lifecycle policies to expire obsolete image tags while preserving the approved releases required for rollback.

**Q: Why is NAT Gateway disabled in our demo?**  
A: To avoid NAT Gateway costs during a short-lived classroom demo. This is a trade-off, not a universal best practice; production networking should use private worker nodes and a secure, reliable egress design.

---

## 5. Official references for further study

- [AWS Well-Architected Security Pillar — design principles](https://docs.aws.amazon.com/wellarchitected/latest/framework/sec-design-principles.html)
- [AWS Well-Architected — securely store and use secrets](https://docs.aws.amazon.com/wellarchitected/latest/framework/sec02-bp03.html)
- [AWS EKS — cost optimization best practices](https://docs.aws.amazon.com/eks/latest/best-practices/cost-opt.html)
- [AWS EKS — compute and autoscaling cost guidance](https://docs.aws.amazon.com/eks/latest/best-practices/cost-opt-compute.html)
- [AWS Well-Architected — cost awareness and usage](https://docs.aws.amazon.com/wellarchitected/2025-02-25/framework/cost-aware.html)
- [AWS credentials action — GitHub OIDC setup](https://github.com/aws-actions/configure-aws-credentials#quick-start-oidc-recommended)
- [GitHub Actions — deploy to AWS](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/amazon-elastic-container-service)

## Final reminder

For the viva, clearly label statements as **implemented now** or **proposed future enhancement**. A documented plan is useful design understanding, but it is not evidence that a control has already been deployed.
