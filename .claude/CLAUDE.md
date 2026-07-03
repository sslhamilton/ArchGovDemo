# ArchGovDemo

This repository is a proof-of-concept for two complementary controls that keep teams building infrastructure aligned with company governance:

- **Probabilistic control:** this project's `governance-review` skill and `governance-reviewer` subagent read `governance/` and determine which policies apply before any design or Terraform is written.
- **Deterministic control:** `policy/` contains OPA/Rego policies that mirror `governance/` 1:1. They run as a local pre-flight check (`conftest test infra/plan.json --policy policy --all-namespaces`) before any change is proposed, and again as the CI gate on every pull request.

## Working in this repo

Before designing or building any application code or infrastructure change (in `app/` or `infra/`), check `governance/` for applicable policies. If a change touches `infra/`, always run a local `terraform plan` + `conftest test` pass before presenting the change, and revise until it's clean.

The governance corpus lives in `governance/`:
- `security-baseline.md`
- `tagging-cost.md`
- `architecture-patterns.md`
- `data-residency.md`
