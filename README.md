# Web Game Infrastructure — Terraform & GitLab CI/CD

This repository contains the Infrastructure as Code (IaC) definition in Terraform, stub web game components (`game-client`, `game-backend`, `game-shared`), and a modular GitLab CI/CD pipeline for the `dev`, `staging`, and `production` environments.

## Repository Structure

- `terraform/modules/` — reusable modules:
  - `registry` — GCP Artifact Registry Docker repository for backend images.
  - `static-site` — GCS bucket configured for static client hosting and a Cloudflare DNS record.
  - `gke` — GKE cluster and node pool.
  - `backend-workload` — Kubernetes `Namespace`, `Deployment`, and `Service` for the backend service.
- `terraform/environments/` — isolated environments (`dev`, `staging`, `production`) with their own `main.tf`, `variables.tf`, and `terraform.tfvars` files.
- `terraform/backend.tf` — GCS backend configuration with separate state `prefix` paths per environment.
- `game-shared/` — stub shared library module.
- `game-client/` — stub static frontend client.
- `game-backend/` — stub backend service with a `Dockerfile` and a `/health` endpoint.
- `ci/` and `.gitlab-ci.yml` — modular GitLab CI/CD jobs (`shared-lib`, `client`, `backend`, `terraform`) organized across stages (`validate_build`, `test`, `plan`, `deploy`).

## Repository Layout

```
.
├── README.md
├── .gitlab-ci.yml                  # stages + includes of the ci/ files
├── ci/
│   ├── terraform.gitlab-ci.yml     # fmt/validate, plan, apply per environment
│   ├── backend.gitlab-ci.yml       # test, build image, push, deploy to GKE
│   ├── client.gitlab-ci.yml        # build, test, sync to GCS bucket
│   └── shared-lib.gitlab-ci.yml    # build + test of game-shared
├── terraform/
│   ├── backend.tf                  # GCS backend reference (see Known gaps)
│   ├── modules/
│   │   ├── registry/               # Artifact Registry (Docker)
│   │   ├── static-site/            # GCS bucket + Cloudflare DNS record
│   │   ├── gke/                    # GKE cluster + node pool
│   │   └── backend-workload/       # k8s Namespace, Deployment, Service
│   └── environments/
│       ├── dev/                    # main.tf, variables.tf, terraform.tfvars
│       ├── staging/
│       └── production/
├── game-client/                    # stub static build
├── game-backend/                   # stub server + Dockerfile
└── game-shared/                    # stub library
```

## Architectural Decisions and Assumptions

1. **Single GKE cluster with namespace-based isolation (`dev`, `staging`, `production`):**
   - Reduces overhead costs and operational complexity compared to maintaining three separate clusters for a test/smaller-scale setup, while namespaces logically separate environments. For larger-scale production workloads, separate clusters per environment or stricter `NetworkPolicy` and `ResourceQuota` resources can be introduced.
2. **GCS for static hosting + Cloudflare DNS:**
   - The client application is built into static assets and synced to a GCS bucket, while Cloudflare manages the DNS record and provides the CDN/TLS layer in front of the application.
3. **State and variable isolation per environment:**
   - Each environment (`dev`, `staging`, `production`) has its own `terraform.tfvars` file and uses a dedicated GCS state `prefix` (`environments/dev`, `environments/staging`, `environments/production`).
4. **No real cloud accounts or secrets in the repository:**
   - All GCP, Cloudflare, and GKE values in `terraform.tfvars` are placeholders. Real credentials and secrets (e.g., GCP service account / Workload Identity Federation, Cloudflare API token, bucket/cluster names) should be supplied via GitLab CI/CD variables.
   - `cloudflare_record` is declared and verified via `terraform validate`; running a full `terraform plan` against the Cloudflare provider requires a valid Cloudflare API token.
5. **Control of manual and automatic deploy/apply steps:**
   - `dev` can automatically run certain steps on its corresponding branch, while `staging` and `production` deploy/apply steps are configured with `when: manual` for safer change control.

## Local Terraform Verification

```bash
cd terraform/environments/dev
terraform init -backend=false
terraform fmt -recursive ../..
terraform validate
terraform plan -var-file=terraform.tfvars \
  -target=module.registry \
  -target=module.gke \
  -target=module.backend_workload \
  -target=module.static_site.google_storage_bucket.client_site
