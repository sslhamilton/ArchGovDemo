# ArchGovDemo: Design Doc

## Motivation

Two ways to enforce organisational architecture/governance standards on teams building with AI coding agents:

**The old way.** Governance is a manual gate before anyone touches a keyboard: an architecture review board, a checklist, a human sign-off, all before a line of code exists. Once building starts, the technical guardrails are blunt and late-cycle — an SCP/RCP or IAM boundary throws an opaque "access denied" mid-deploy with no explanation of why or what to do instead, or worse, AWS Config remediation silently deletes a non-compliant resource after the fact with no warning at all. Developers learn policy by hitting a wall, not by understanding it. The feedback loop is slow, adversarial, and disconnected from the moment a decision was actually made.

**This demo's way.** Governance shifts left into the design/code loop itself, using two complementary kinds of control:

- **Probabilistic control** — an agent that reads and reasons about company governance standards *while a developer is still describing what they want to build*, explaining which policies apply and why, in plain language, before any infrastructure code exists. It composes into however a team already builds with Claude Code — no special command required.
- **Deterministic control** — OPA/Rego policies, hand-authored as a 1:1 mirror of the same governance docs, used first as the agent's own local pre-flight check (so it can catch and fix its own mistakes before presenting a design), and then as a CI gate that blocks anything — agent-built or hand-edited — that violates policy, with specific, actionable failure output instead of a generic deny.

The demo proves both layers matter: the probabilistic layer catches issues early and explains itself, including self-correcting its own mistakes; the deterministic layer is the backstop that catches anything — including a developer who bypassed the agent entirely — with precision the blunt tools of the old way never had.

## Audience & Delivery

External audience (conference/blog/client-facing). Delivered as a real, working public GitHub repo: a live walkthrough (in person or recorded) where the agent is run for real, a real PR is opened, and GitHub Actions genuinely executes the OPA checks — nothing faked or pre-scripted as slides.

## Repo Layout

```
governance/                        # company policy docs (markdown) — steering source of truth
  security-baseline.md
  tagging-cost.md
  architecture-patterns.md
  data-residency.md
.claude/
  CLAUDE.md                        # project instructions, reinforces governance discipline
  skills/governance-review/        # ambient skill — reads governance/, produces review artifact
  agents/governance-reviewer.md    # subagent dispatched by the skill
  hooks/                           # SessionStart hook injecting the governance-check directive
app/                                # minimal Node.js/Express "hello" API + /health endpoint
infra/                              # Terraform (AWS) for the app's infra
policy/                             # Rego policies, 1:1 mirror of governance/, + opa test files
.github/workflows/
  governance-ci.yml                # terraform plan -> OPA/conftest gate
README.md                           # narrative walkthrough for the external audience
docs/superpowers/specs/             # this design doc
```

## Governance Corpus

Four markdown docs under `governance/`, eight policies total, written as a fictional company's standards:

| Doc | # | Policy |
|---|---|---|
| `security-baseline.md` | 1 | No public S3 buckets — public access must be blocked |
| | 2 | No unrestricted ingress (`0.0.0.0/0`) except ports 80/443 |
| `tagging-cost.md` | 3 | Required tags on every resource: `Owner`, `CostCenter`, `Environment` |
| | 4 | Approved compute sizes only (cost control) |
| `architecture-patterns.md` | 5 | Compute must use the approved Fargate pattern — no raw EC2 |
| | 6 | Internet-facing traffic must go through the approved ALB pattern; compute has no direct public IP |
| `data-residency.md` | 7 | Resources restricted to an approved region (e.g. `eu-west-1`) |
| | 8 | Data-storage resources must have encryption at rest and versioning enabled |

## Harness Mechanism: Ambient Governance Review

Governance review must not depend on a developer remembering to invoke a special command. It works the same way skill-discovery already works in Claude Code (as demonstrated by `using-superpowers` in this very project): a strongly-triggering skill description plus a structural reinforcement, not a bespoke required entry point.

- **`governance-review` skill** (`.claude/skills/governance-review/`): described to auto-trigger — "Use before or alongside designing, planning, or building any application code or infrastructure change — reviews company governance standards in `governance/` and determines which policies apply." Composes with `brainstorming` and `writing-plans` rather than replacing them; any of those flows can pull it in.
- **`governance-reviewer` subagent** (`.claude/agents/governance-reviewer.md`): dispatched by the skill, reads every file in `governance/`, and produces a **Governance Review artifact** — a markdown file listing which of the 8 policies apply to the request and why. Design/plan output is expected to cite this artifact.
- **`SessionStart` hook**: injects a short directive at the start of every session — "This project has governance standards in `governance/`. Before any design or build work, check which policies apply." This is reinforcement of the trigger, not the sole mechanism; it mirrors the hook already used to establish `using-superpowers` discipline in this project.

## Local Self-Correction Loop

After the harness generates Terraform, before ever presenting a design to the human, it runs the same deterministic check CI will later run: `terraform plan` → `conftest test` against `policy/`. If violations are found, the agent revises the Terraform and re-checks, iterating until clean. This gives OPA two roles: a local feedback loop the agent uses on itself, and the CI backstop for anything that skipped the harness. The demo task will be chosen so the agent's first draft plausibly trips a subtler policy (e.g. an oversized Fargate task or a missing tag) — not staged, so the correction is real.

## Example App & Infra

- **App** (`app/`): minimal Node.js/Express service with a `/health` endpoint. The application logic is not the point — it exists to give the infra a reason to be built.
- **Infra** (`infra/`, Terraform/AWS): S3 bucket (uploads/assets), ECS Fargate service behind an ALB, security group, IAM role, tags applied throughout, region pinned. Chosen specifically to exercise all 8 policies (see table below).
- The AWS provider uses `skip_credentials_validation` / `skip_requesting_account_id` / dummy keys (the established LocalStack-testing pattern) so `terraform plan` runs fully offline in CI — no real AWS account, credentials, or cost required anywhere in this demo.

### Policy → Rego Mapping

| # | Policy | Rego check |
|---|---|---|
| 1 | No public S3 buckets | `aws_s3_bucket_public_access_block` exists and blocks all public access |
| 2 | No unrestricted ingress except 80/443 | security group ingress rules reject `0.0.0.0/0` on any other port |
| 3 | Required tags | every taggable resource has `Owner`, `CostCenter`, `Environment` |
| 4 | Approved compute sizes | Fargate task cpu/memory within an approved tier |
| 5 | Approved compute pattern | no raw `aws_instance` (EC2) resources present |
| 6 | ALB-only internet entry | Fargate service has no public IP; ALB is the only public entry point |
| 7 | Approved region(s) only | provider/resource region is in the allowed list |
| 8 | Encryption + versioning | S3 bucket has SSE and versioning enabled |

Each `policy/*.rego` file mirrors one governance doc 1:1, with matching `opa test` unit tests, so policies are verified like real code rather than trusted blindly.

## CI Pipeline

`.github/workflows/governance-ci.yml`, triggered on PRs touching `infra/`:

1. `terraform init` / `validate` / `plan -out=tfplan` (offline, dummy credentials)
2. `terraform show -json tfplan > plan.json`
3. `conftest test plan.json -p policy/` — fails the workflow with specific rule + resource output on any violation
4. `opa test policy/` — runs the Rego unit tests independently of any given plan

## Demo Scenarios

1. **Compliant build** — developer describes the feature; `governance-review` triggers ambiently; agent produces the Governance Review artifact, designs, generates Terraform, self-corrects locally via conftest until clean, opens a PR; CI passes.
2. **Self-correction** (embedded in scenario 1) — the agent's first draft trips a real policy (e.g. compute size or a missing tag); local conftest catches it; the agent revises before the PR is ever opened. Demonstrates OPA as a feedback loop, not only a gate.
3. **Bypass, blocked by CI** — a second PR simulates a developer who skipped the agent entirely and hand-edited Terraform, introducing 3 violations spanning different domains: a public S3 bucket (security), missing required tags (cost), and a raw EC2 instance instead of the approved Fargate pattern (architecture). CI fails with three distinct, specific rule violations, blocking merge — proof the deterministic layer catches what never passed through governance review at all.

## Testing & Verification

- `opa test policy/` for policy correctness.
- `terraform validate` / `plan` dry runs to confirm the compliant infra passes `conftest` cleanly.
- Manual rehearsal of all three scenarios end-to-end (agent build, self-correction, bypass PR) as the actual demo verification — this is a live-walkthrough demo, so the rehearsal *is* the test plan.

## Future Work (not built in this pass)

- **PDF → markdown governance ingestion agent**: an agent that takes human-readable governance documents (PDF) and converts them into the markdown files in `governance/`.
- **Markdown → Rego generator agent**: an agent that takes `governance/` docs and generates the corresponding `policy/*.rego` files. Open question to resolve when this is designed: how an auto-generated Rego policy gets verified as actually reflecting its source markdown before being trusted as a CI gate (e.g. required `opa test` coverage, human review gate, or agent-authored test cases reviewed alongside the policy).
- **Governance MCP server**: centralise `governance/` (and potentially the compiled `policy/` bundle) behind an MCP server so it scales to thousands of teams/repos at the fictitious company from one source of truth, rather than each repo vendoring its own copy. This would let both the agent harness and every repo's CI gate pull from the same, always-current source — guaranteeing they can't drift out of sync — and opens the door to per-team policy scoping and centralized audit logging of which policies were served to which agent run.
