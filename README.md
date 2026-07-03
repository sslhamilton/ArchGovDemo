# ArchGovDemo

## The problem this demo solves

Two ways to enforce organisational architecture/governance standards on teams building with AI coding agents:

**The old way.** Governance is a manual gate before anyone touches a keyboard: an architecture review board, a checklist, a human sign-off, all before a line of code exists. Once building starts, the technical guardrails are blunt and late-cycle — an SCP/RCP or IAM boundary throws an opaque "access denied" mid-deploy with no explanation of why or what to do instead, or worse, AWS Config remediation silently deletes a non-compliant resource after the fact with no warning at all. Developers learn policy by hitting a wall, not by understanding it.

**This demo's way.** Governance shifts left into the design/code loop itself, using two complementary kinds of control:

- **Probabilistic control** — an agent that reads and reasons about company governance standards while a developer is still describing what they want to build, explaining which policies apply and why, in plain language, before any infrastructure code exists. It composes into however a team already builds with Claude Code — no special command required.
- **Deterministic control** — OPA/Rego policies, hand-authored as a 1:1 mirror of the same governance docs, used first as the agent's own local pre-flight check (so it can catch and fix its own mistakes before presenting a design), and then as a CI gate that blocks anything — agent-built or hand-edited — that violates policy, with specific, actionable failure output instead of a generic deny.

## Repo tour

```
governance/          company policy docs (markdown) — steering source of truth
.claude/
  CLAUDE.md           project instructions, reinforces governance discipline
  skills/governance-review/   ambient skill — reads governance/, produces review artifact
  agents/governance-reviewer.md   subagent dispatched by the skill
  hooks/, settings.json   SessionStart hook injecting the governance-check directive
app/                  minimal Node.js/Express "hello" API + /health endpoint
infra/                Terraform (AWS) for the app's infra
policy/               Rego policies, 1:1 mirror of governance/, + opa test files
.github/workflows/    governance-ci.yml — terraform plan -> OPA/conftest gate
```

## Try it yourself

1. **Compliant build (agent-driven).** Open this repo in Claude Code and ask it to add a small feature touching `infra/` (e.g. "add a DynamoDB table for session storage, tagged like everything else here"). The `governance-review` skill triggers ambiently — no special command needed — dispatches the `governance-reviewer` subagent, and produces a Governance Review before any Terraform exists. Watch it run `terraform plan` + `conftest test` locally and self-correct if its first draft trips a policy, before ever opening a PR.
2. **Bypass, blocked by CI.** Check out the `bypass-demo` branch (or reproduce it: hand-edit `infra/` without going through the agent) and open a PR. GitHub Actions runs `opa test` and `terraform plan` → `conftest test`, and fails with specific, traceable violations — proof the deterministic layer catches what never passed through governance review at all.

## Policy reference

| # | Policy | Governance doc | Rego |
|---|---|---|---|
| 1 | No public S3 buckets | `governance/security-baseline.md` | `policy/security_baseline.rego` |
| 2 | No unrestricted ingress except 80/443 | `governance/security-baseline.md` | `policy/security_baseline.rego` |
| 3 | Required tags (Owner, CostCenter, Environment) | `governance/tagging-cost.md` | `policy/tagging_cost.rego` |
| 4 | Approved compute sizes | `governance/tagging-cost.md` | `policy/tagging_cost.rego` |
| 5 | Approved Fargate pattern (no raw EC2) | `governance/architecture-patterns.md` | `policy/architecture_patterns.rego` |
| 6 | ALB-only internet entry | `governance/architecture-patterns.md` | `policy/architecture_patterns.rego` |
| 7 | Approved region only (`eu-west-1`) | `governance/data-residency.md` | `policy/data_residency.rego` |
| 8 | Encryption + versioning on data storage | `governance/data-residency.md` | `policy/data_residency.rego` |

## Future work

- **PDF → markdown governance ingestion agent** — convert human-readable governance PDFs into the markdown files in `governance/`.
- **Markdown → Rego generator agent** — generate `policy/*.rego` directly from `governance/` docs, with a verification step (test coverage, human review, or agent-authored test cases) before a generated policy is trusted as a CI gate.
- **Governance MCP server** — centralize `governance/` and the compiled `policy/` bundle behind an MCP server so every team/repo pulls from one source of truth instead of vendoring a copy, enabling per-team policy scoping and centralized audit logging.
