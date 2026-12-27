# HCP Terraform delivery, dev to prod

One command sets up an HCP Terraform project where pull requests get a plan, merges get a run, prod waits for a person, and no AWS key is stored anywhere. (HCP Terraform is the current name for Terraform Cloud.)

[Walk through a run in your browser](https://gerardrecinto.github.io/terraform-infra-blueprints/hcp-terraform.html)

## Try it with no account

```bash
git clone https://github.com/gerardrecinto/terraform-infra-blueprints
cd terraform-infra-blueprints/hcp-terraform
./demo.sh
```

What you need: [Terraform](https://developer.hashicorp.com/terraform/install) 1.11 or newer, [OPA](https://www.openpolicyagent.org/docs/#running-opa) 1.x and `jq`. On a Mac: `brew install hashicorp/tap/terraform opa jq`. The first run downloads the AWS provider.

The demo plans two changes with fake AWS keys and runs the real policies on the real plan JSON:

```text
1. network stack, dev workspace
Plan: 3 to add, 0 to change, 0 to destroy.
  => policies passed
2. a bad change, dev workspace
Plan: 3 to add, 0 to change, 0 to destroy.
  advisory   aws_nat_gateway.extra adds a NAT gateway, which bills hourly and per GB
  mandatory  aws_instance.big is missing tags: cost_center, environment, owner
  mandatory  aws_nat_gateway.extra is missing tags: cost_center, environment, owner
  mandatory  aws_security_group.ssh is missing tags: cost_center, environment, owner
  mandatory  aws_security_group.ssh opens ports 22-22 to 0.0.0.0/0
  mandatory  aws_instance.big uses m7i.8xlarge. Non-prod stops at large
  => run stopped
Both came out as expected.
```

## What gets created

```mermaid
flowchart LR
  PR[Pull request] -->|plan only| P[Speculative plan]
  M[Merge to main] --> R[Run]
  R --> PL[Plan role: read] --> O{OPA policies}
  O -->|mandatory fails| S[Stopped]
  O -->|pass, dev| A[Apply role: write]
  O -->|pass, staging or prod| H[Person confirms] --> A
  A -->|network applied| T[Service run queued]
```

| Piece | Setting | Why |
|---|---|---|
| Workspaces | `network` and `service`, each for dev, staging and prod | Six states, so a bad apply in one cannot touch the others |
| Environments | All follow `main` | Promotion is a confirm in the next workspace. Branches per environment drift apart |
| Apply | Only dev applies by itself | A validation rule refuses `auto_apply` on prod |
| AWS login | OIDC, one plan role and one apply role per workspace | A pull request can only reach a role that reads |
| Variables | A shared set on the project, plus role, environment and CIDR on each workspace | Shared values live once. The optional Datadog key is write-only, so it is not in state |
| Order | Run trigger from `network` to `service` | Service reads the VPC ID from network state, so it reruns when that changes |
| Policies | Four mandatory, one advisory | Tags, public ports, instance size, prod deletes, NAT cost |
| Drift | Health assessments on | Finds console changes |

## Use it for real

Not done here: this has never been applied to a live HCP Terraform organization or AWS account. The tests use mocks and the demo uses fake keys. To apply it you need:

1. An HCP Terraform organization, and `terraform login`.
2. AWS credentials that can create an OIDC provider and IAM roles. This is the one bootstrap step that needs them. An account can hold only one provider for `app.terraform.io`, so import it if you have one.
3. The HCP Terraform GitHub App installed on your repo, and its installation ID (`ghain-...`).

```bash
terraform init
terraform plan -var organization=YOUR_ORG \
  -var 'vcs={repository="you/your-repo",github_app_installation_id="ghain-XXXX"}'
```

Read the plan before you apply. Policy enforcement and health assessments depend on your [HCP Terraform plan](https://developer.hashicorp.com/terraform/cloud-docs/overview), so check that page first. `-var drift_detection=false` turns assessments off.

This root keeps its own state on your machine until you give it a `cloud` block. It manages IAM trust, so move it to a locked-down workspace that its own workspaces cannot reach.

## When a run goes wrong

| What you see | What to do |
|---|---|
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Compare the role's trust subject with the organization, project, workspace and phase. All four must match exactly. A renamed workspace is the usual cause |
| Workspace is locked | A run or a person holds it. Open the lock to see who. Finish or discard that run. Force unlock only when you know nothing is applying |
| Apply failed halfway | State holds what was created. Fix the cause and run again. Do not roll state back: the resources still exist |
| State itself is wrong | Lock the workspace, then use **Advanced** on an older state version to roll back. Run a plan before anything else |
| Drift reported | Wanted the change? Put it in code. Did not? Run an apply to put it back. A refresh-only run accepts it into state without changing AWS |
| Service failed after a network change | It read an output that is gone or renamed. Add the new output first, move service to it, then remove the old one |

## Which tool runs your Terraform

| Tool | What it is | Pick it when |
|---|---|---|
| Terraform CLI | The engine. You bring state, locking and CI | One team, one pipeline that already works |
| OpenTofu | Open source fork of the engine, under the Linux Foundation. Has built-in state encryption | The Business Source License is a problem |
| Terragrunt | A wrapper over either engine that cuts repeated config and orders many units. See [`live/`](../live) | Many accounts and regions with near-identical stacks |
| HCP Terraform | Hosted state, locking, runs, policy and drift checks | You want the workflow and do not want to run it. Costs money per resource past the free tier |
| Terraform Enterprise | The same product on your own servers | State or runs cannot leave your network |
| Atlantis | Self-hosted bot that plans and applies from pull request comments | You want pull request runs, own the server, and can hold the credentials it needs |

## Trade-offs

- **`terraform_remote_state` over `tfe_outputs`.** HashiCorp recommends `tfe_outputs`, since it reads outputs without full state access. It also needs a stored API token. Here the run's own token works and network state is shared with one workspace only. Switch if network state ever holds a secret.
- **Policies uploaded from this repo over a separate policy repo.** One pull request can change a rule and the code it blocks, so protect `policies/` with CODEOWNERS.
- **Regional `*` on EC2 actions.** Create and Describe calls mostly do not take a resource, so the roles are limited by action and region. A separate AWS account per environment is the stronger wall.
