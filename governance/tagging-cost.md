# Tagging & Cost Governance

Applies to all billable AWS resources. Enforced automatically in CI via `policy/tagging_cost.rego`.

## 3. Required tags

Every resource that supports tags must carry all three of:

- `Owner` — the team or individual accountable for the resource
- `CostCenter` — the cost center the spend should be attributed to
- `Environment` — e.g. `demo`, `staging`, `production`

**Why:** untagged resources cannot be attributed to a team for cost allocation or incident response, and tend to be the ones nobody remembers to decommission.

## 4. Approved compute sizes

Fargate task definitions may request at most **512 CPU units** and **1024 MiB memory**. Larger sizes require a documented exception signed off by the platform team, since they meaningfully change the cost profile of a service.

**Why:** unreviewed compute sizing is one of the largest sources of avoidable cloud spend.
