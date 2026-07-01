# Data Residency & Compliance

Applies to all AWS infrastructure. Enforced automatically in CI via `policy/data_residency.rego`.

## 7. Approved region only

All infrastructure must be deployed in `eu-west-1`. This is the only region approved for this workload under our current data-processing agreements.

**Why:** several of our customer contracts require EU data residency; deploying outside the approved region risks a compliance breach regardless of intent.

## 8. Encryption and versioning for data-storage resources

S3 buckets and other data-storage resources must have server-side encryption enabled and, where the resource supports it, versioning enabled.

**Why:** encryption at rest and versioning are baseline expectations in every customer security questionnaire we receive, and versioning is our primary defense against accidental or malicious deletion.
