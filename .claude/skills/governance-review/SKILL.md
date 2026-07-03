---
name: governance-review
description: Use before or alongside designing, planning, or building any application code or infrastructure change in this repository — reviews company governance standards in governance/ and determines which policies apply before any design or code exists.
---

# Governance Review

This repository has organisational governance standards in `governance/` that every application and infrastructure change must comply with. This skill makes sure those standards are reviewed before design or implementation, not after.

## When this applies

Any time you are about to design, plan, or write code that touches `app/` or `infra/` — a new feature, a new resource, a change to an existing resource. If there's any chance a change touches infrastructure or the application's behavior, treat this skill as applicable.

## Process

1. Dispatch the `governance-reviewer` subagent with the task description you were given. It will read `governance/` in full and return a Governance Review listing which of the 8 policies apply and why.
2. Do not proceed to design until you have that Governance Review. Treat its "Constraints for the design" section as hard requirements, not suggestions.
3. Design and generate the change (Terraform, application code, or both) so that it satisfies every applicable constraint.
4. If the change touches `infra/`, run the local pre-flight check before presenting the change as done:
   - `terraform -chdir=infra init`
   - `terraform -chdir=infra plan -out=tfplan`
   - `terraform -chdir=infra show -json tfplan > infra/plan.json`
   - `conftest test infra/plan.json --policy policy --all-namespaces`
5. If `conftest` reports any violations, revise the Terraform and repeat step 4 until it passes cleanly. Do not present a change that fails this check.
6. Present the Governance Review, the design, and the generated change together, so the applicable policies and how the change satisfies them are visible.
