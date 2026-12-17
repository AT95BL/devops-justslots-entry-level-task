# Web Game Infrastructure: Terraform + GitLab CI/CD

Infrastructure as Code (Terraform on GCP + Cloudflare) and GitLab CI/CD pipelines for a small web game made of three codebases, deployed to three environments (`dev`, `staging`, `production`).

| Codebase | What it is | How it runs | Where it ends up |
|---|---|---|---|
| `game-client` | Static front-end build (JS/HTML/assets) | Static files behind a CDN | GCS bucket, fronted by Cloudflare |
| `game-backend` | Node.js API / game server | Container on GKE | Artifact Registry image, Kubernetes Deployment + Service |
| `game-shared` | Shared TypeScript/JS library | Versioned package | GitLab Package Registry |

The three application folders are **stubs** (a trivial `package.json`, a `/health` HTTP server and a Dockerfile). They exist only to make the pipelines meaningful; the focus here is the infrastructure and the pipelines.

> **Status note:** the "Known gaps" section near the end lists what does not work yet or only works on paper. Please read it. I preferred to document those points honestly rather than hide them.

---

## 1. Repository layout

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

### Terraform modules

| Module | Creates | Key inputs | Outputs |
|---|---|---|---|
| `registry` | `google_artifact_registry_repository` (Docker) | `project_id`, `location`, `repository_id` | `repository_url` |
| `static-site` | `google_storage_bucket` (website config, uniform bucket-level access) + `cloudflare_record` (proxied CNAME) | `bucket_name`, `cloudflare_zone_id`, `record_name`, `origin_target`, `proxied` | `bucket_name`, `bucket_url`, `dns_hostname` |
| `gke` | `google_container_cluster` (default pool removed) + autoscaling `google_container_node_pool` | `project_id`, `region`, `cluster_name`, `environment`, `machine_type`, node counts | `cluster_name`, `endpoint`, `cluster_ca_certificate` (sensitive) |
| `backend-workload` | `kubernetes_namespace`, `kubernetes_deployment`, `kubernetes_service` | `namespace`, `image`, `replicas`, `container_port`, `service_port`, `env_vars` | `namespace`, `service_name` |

Each module has its own `variables.tf` with descriptions and `outputs.tf`, so it can be reused on its own.

---

## 2. Environment strategy

**Chosen approach: one folder per environment (`terraform/environments/<env>`), each with its own `terraform.tfvars`, all calling the same modules.**

- Per-environment differences (project ID, bucket name, DNS record, cluster name, image) live **only** in `terraform.tfvars`.
- Resource definitions live **only** in `modules/`.
- Separate folders (rather than workspaces) were chosen because each environment has its own state, its own GCP project and its own pipeline gate. A folder is explicit and visible in a code review, whereas a workspace is easy to apply to by mistake.

### Isolation between environments

Each environment gets **its own GCP project and its own GKE cluster**. The Kubernetes namespace inside the cluster is named after the environment (`dev`, `staging`, `production`).

Why separate clusters/projects rather than one shared cluster with namespaces:

- **Blast radius:** a bad deploy, runaway workload or misconfigured node pool in `dev` cannot affect `production`.
- **IAM:** production credentials can be scoped to the production project only, and dev credentials never touch it.
- **State:** each environment has its own state file, so an apply in one environment cannot lock or corrupt another.
- **Cost trade-off:** three clusters cost more than one. For this exercise `dev`/`staging` use small `e2-medium` nodes. With more time I would make `dev` zonal and scale it down out of hours.

### Remote state

State is stored in a GCS bucket with a **separate `prefix` per environment**:

| Environment | State location |
|---|---|
| dev | `gs://<tfstate-bucket>/environments/dev` |
| staging | `gs://<tfstate-bucket>/environments/staging` |
| production | `gs://<tfstate-bucket>/environments/production` |

The prefix is passed at init time by CI: `terraform init -backend-config="prefix=environments/<env>"`. The state bucket itself is a bootstrap resource that must exist before the first `init` (see "Bootstrap" below). It should have object versioning enabled.

---

## 3. Client hosting and CDN

- `game-client` is built to static files and synced to a **GCS bucket** (`uniform_bucket_level_access = true`, `index.html` as main and not-found page, which suits a single-page app).
- **Cloudflare** holds a **proxied CNAME** per environment, so traffic goes through Cloudflare's CDN/TLS:
  - dev: `dev.<domain>`
  - staging: `staging.<domain>`
  - production: `www.<domain>` (an apex record is also possible with Cloudflare's CNAME flattening)
- A CNAME to `c.storage.googleapis.com` only serves a bucket whose **name equals the hostname**, and the bucket must be readable by Cloudflare. See Known gaps.

---

## 4. Backend on GKE

- The backend image is stored in **Artifact Registry** (one repository per environment, created by the `registry` module).
- The `backend-workload` module creates a `Namespace`, a `Deployment` and a `ClusterIP` `Service`.
- **Terraform owns the shape of the workload; CI owns the image version.** CI deploys a new image with `kubectl set image` using the commit SHA, then waits on `kubectl rollout status`. See Known gaps for the drift this creates.

---

## 5. CI/CD pipelines

Stages: `validate_build` → `test` → `plan` → `deploy`. The root `.gitlab-ci.yml` includes one file per component. Jobs only run when relevant paths changed (`rules:changes`).

| Component | Jobs | Behaviour |
|---|---|---|
| **Terraform** | `terraform_fmt_validate`, `terraform_plan_{dev,staging,prod}`, `terraform_apply_{dev,staging,prod}` | `fmt -check` and `validate` for all three environments (with `init -backend=false`), then plan per environment. Apply: **dev automatic** on `dev`/`main`, **staging and production manual**. |
| **game-backend** | `backend_test`, `backend_deploy_{dev,staging,prod}` | Test, then build image, push to Artifact Registry, update the Deployment and wait for rollout. dev automatic, staging and prod manual. |
| **game-client** | `client_build`, `client_test`, `client_deploy_{dev,staging,prod}` | Build, test, then `gsutil rsync` of `dist/` to the environment's bucket. dev automatic, staging and prod manual. |
| **game-shared** | `shared_lib_build`, `shared_lib_test` | Build and test only. **Publishing is not implemented yet** (see Known gaps). |

### Required CI/CD variables (Settings → CI/CD → Variables)

No credential or token is stored in the repository. Everything below is configured in GitLab. Production values must be **Protected** (and sensitive ones **Masked**), and ideally scoped to the matching GitLab environment.

| Variable | Used by | Notes |
|---|---|---|
| `GCP_SA_KEY` | backend, client | Service-account key JSON. Masked/protected. Ideally one per environment. |
| `GCP_PROJECT_ID`, `GCP_REGION` | backend, client | Per environment. |
| `AR_REPO_DEV` / `_STAGING` / `_PROD` | backend | Artifact Registry repository IDs. |
| `GKE_CLUSTER_DEV` / `_STAGING` / `_PROD` | backend | Cluster names. |
| `GCS_STATIC_BUCKET_DEV` / `_STAGING` / `_PROD` | client | Target buckets. |
| `TF_VAR_cloudflare_api_token` | terraform | Masked/protected. |
| Terraform state bucket | terraform | Bucket name for the GCS backend. |

---

## 6. How to run it

### Local verification (no cloud account needed)

```bash
cd terraform/environments/dev

terraform fmt -recursive ../..
terraform init -backend=false
terraform validate
```

A plan against placeholder credentials needs fake credentials in the right format and no refresh:

```bash
export GOOGLE_OAUTH_ACCESS_TOKEN="fake-token"
export CLOUDFLARE_API_TOKEN="$(printf 'a%.0s' {1..40})"   # Cloudflare provider expects a 40-char token
terraform plan -refresh=false -var-file=terraform.tfvars | tee ../../../docs/plan-dev.txt
```

Save the `fmt`, `validate` and `plan` output for each environment under `docs/`.

### Bootstrap (one-time, real deployment)

1. Create the GCP projects (one per environment) and enable the Compute, Container, Artifact Registry and Storage APIs.
2. Create a GCS bucket for Terraform state with versioning enabled.
3. Create a service account for CI with the minimum roles needed, and store its key (or better, a Workload Identity Federation setup) in GitLab variables.
4. Create the Cloudflare API token (DNS edit on one zone only) and store it in GitLab.
5. Replace the placeholder values in each `terraform.tfvars`.

---

## 7. Assumptions

1. **Placeholders everywhere:** project IDs, bucket names, zone ID and domain are invented. They are consistent per environment and configurable through `terraform.tfvars`.
2. **One GCP project and one GKE cluster per environment** (see section 2). I assumed isolation matters more than cost.
3. **Region `europe-central2`** for all resources, chosen only as a sensible default.
4. **Branch model (current CI):** `dev` branch deploys to dev, `staging` branch to staging, and `main` deploys to production behind a manual gate. This is simple but has overlap on `main`, and I would change it (see section 8).
5. **Application code is out of scope.** Test commands in the stubs only `echo`.
6. **Manual jobs are the production gate.** I assumed a manual click is enough for this exercise. In a real setup I would add protected environments with required approvers.

---

## 8. Known gaps (honest list)

These are things I found when reviewing my own work. Please treat them as "not done yet", not as design decisions.

**Terraform**
- **Environments repeat their `main.tf` and `variables.tf`.** They are identical in all three folders. Planned fix: a thin per-environment `main.tf`, or one root module driven by `-var-file` and `-backend-config` files.
- **Remote state isn't wired in yet.** `terraform/backend.tf` is outside the environment folders (so it isn't loaded) and has `dev` hardcoded. Fix: an empty `backend "gcs" {}` block in each environment, with bucket and prefix passed at init.
- **Providers contain placeholder tokens** (`access_token`, Kubernetes `token`) and `terraform.tfvars` contains a placeholder Cloudflare token. Both must go: use Application Default Credentials / `GOOGLE_OAUTH_ACCESS_TOKEN`, `google_client_config` for the Kubernetes provider, and `TF_VAR_cloudflare_api_token` from GitLab. Values in `-var-file` override `TF_VAR_*`, so the placeholder would beat a real token.
- **Static site won't actually serve yet:** the bucket name must match the hostname and the bucket needs public read (or a Cloudflare origin rule).
- **Typo:** production `project_id` says `prof`, the image path says `prod`.
- **Dependency lock files** exist only for `dev`; `.gitignore` for `.terraform/` is missing.
- **GKE:** nodes use the default service account with the broad `cloud-platform` scope. Should be a dedicated least-privilege service account. A regional cluster with `node_count = 1` creates three nodes per pool, which is expensive for dev.
- **Deployment:** no resource requests/limits, no readiness/liveness probes (the `/health` endpoint exists) and no security context.
- **Image drift:** Terraform sets the image to `<env>-latest`, while CI sets a commit-SHA image. The next `terraform apply` would roll the app back. Fix: `lifecycle { ignore_changes = [...image] }` on the container.
- The Kubernetes provider is configured from the cluster created in the same apply, which is fragile on a first run. A common fix is to split cluster creation and workload deployment into two applies/states.

**CI/CD**
- **No plan-on-merge-request flow yet.** Jobs have no `merge_request_event` rule. Planned: run fmt/validate/plan on MRs, add `workflow:rules` to avoid duplicate pipelines.
- **Apply does not use the reviewed plan.** Planned: `plan -out=tfplan` as an artifact, `apply tfplan`, and `resource_group` per environment for locking.
- **`game-shared` is not published.** Planned: remove `private`, add `publishConfig` and `.npmrc` with `CI_JOB_TOKEN`, and publish a versioned package to the GitLab Package Registry.
- **Backend deploy job likely fails as written:** `google/cloud-sdk:alpine` has no Docker CLI or `kubectl`/GKE auth plugin. Planned: separate `build` (Docker/kaniko) and `deploy` (cloud-sdk + kubectl) jobs.
- **One shared service-account key** is assumed for all environments. Planned: environment-scoped protected variables, then Workload Identity Federation via GitLab OIDC (`id_tokens`).
- **Manual jobs block the pipeline** unless `allow_failure: true` is set, and production should use a protected GitLab `environment`.

---

## 9. What I would do with more time

1. Fix everything in the Known gaps section, in the order: Terraform structure and state → MR plan flow → shared-lib publish → backend build/deploy split.
2. Workload Identity (GitLab OIDC → GCP) instead of service-account keys.
3. Ingress with managed TLS for the backend behind Cloudflare, plus an HPA.
4. Secret Manager for application secrets.
5. Basic monitoring and alerting (uptime check on `/health`, log routing).
6. Real tests for the stub apps and lockfiles with `npm ci`.
7. Publish the modules with `terraform-docs`-generated documentation and input validation.
