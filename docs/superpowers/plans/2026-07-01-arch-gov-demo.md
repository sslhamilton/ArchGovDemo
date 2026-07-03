# ArchGovDemo Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a working demo repo proving that a probabilistic control (an ambient Claude Code governance-review skill/subagent) and a deterministic control (OPA/Rego policies enforced in GitHub Actions CI) can independently and jointly keep infrastructure-as-code compliant with company governance standards.

**Architecture:** A fictional company's governance standards live as markdown in `governance/`. An ambient Claude Code skill (`governance-review`) + subagent (`governance-reviewer`) + `SessionStart` hook make sure those standards are reviewed before any design or Terraform is written, and the harness self-corrects locally using the same OPA policies CI will later enforce. `policy/` mirrors `governance/` 1:1 in Rego. A minimal Node.js app and a compliant AWS Terraform stack (`infra/`) exercise all 8 policies. GitHub Actions runs `opa test` and `terraform plan` → `conftest test` on every PR touching `infra/` or `policy/`.

**Tech Stack:** Node.js (Express, built-in `node:test`), Terraform (AWS provider), Open Policy Agent + Conftest (Rego), GitHub Actions, Claude Code skills/subagents/hooks.

## Global Constraints

- Terraform `>= 1.5.0`, AWS provider `~> 5.0`.
- Terraform must plan fully offline — no real AWS account, credentials, or cost anywhere in this demo (provider uses `skip_credentials_validation` / `skip_requesting_account_id` / `skip_metadata_api_check` with dummy keys).
- Approved AWS region: `eu-west-1` only.
- Required tags on every taggable resource: `Owner`, `CostCenter`, `Environment`.
- Approved Fargate task size ceiling: `cpu <= 512`, `memory <= 1024`.
- Node.js `>= 18` (uses the built-in `node:test` module — no test framework dependency).
- OPA `v0.68.0`, Conftest `v0.56.0` — pinned so Rego uses classic `deny[msg] { ... }` syntax without requiring `import rego.v1`.
- Every Rego `deny` message cites its source governance doc and policy number (e.g. `governance/security-baseline.md #1`) so CI failures are traceable back to the policy doc.

## Prerequisites

Tools needed on the machine executing this plan: `git`, `gh` (GitHub CLI, authenticated), `node` (>=18), `terraform` (>=1.5), and `opa`/`conftest` binaries (install commands are included in the tasks that need them). This plan assumes the working directory is the repo root (`/Users/seanhamilton/repos/ArchGovDemo`), already `git init`-ed.

---

### Task 1: Repo scaffolding

**Files:**
- Create: `.gitignore`
- Create: `README.md` (stub — replaced with the full narrative in Task 19)

**Interfaces:**
- Produces: a `.gitignore` that keeps `node_modules/`, Terraform state/plan artifacts, and OS cruft out of git for every later task.

- [ ] **Step 1: Create `.gitignore`**

```
node_modules/
*.tfstate
*.tfstate.backup
.terraform/
tfplan
plan.json
.DS_Store
```

- [ ] **Step 2: Create a README stub**

```markdown
# ArchGovDemo

Proof-of-concept: probabilistic governance review (Claude Code skill/subagent) + deterministic policy-as-code (OPA/Rego in CI) keeping infrastructure compliant with company standards.

Full write-up coming in a later task.
```

- [ ] **Step 3: Verify**

Run: `git status --short`
Expected: `.gitignore` and `README.md` listed as untracked.

- [ ] **Step 4: Commit**

```bash
git add .gitignore README.md
git commit -m "chore: scaffold repo"
```

---

### Task 2: Governance corpus

**Files:**
- Create: `governance/security-baseline.md`
- Create: `governance/tagging-cost.md`
- Create: `governance/architecture-patterns.md`
- Create: `governance/data-residency.md`

**Interfaces:**
- Produces: the 8 numbered policies (2 per doc) that every later Rego policy file and the `governance-reviewer` subagent cite by doc name + number.

- [ ] **Step 1: Create `governance/security-baseline.md`**

```markdown
# Security Baseline

Applies to all AWS infrastructure. Enforced automatically in CI via `policy/security_baseline.rego`.

## 1. No public S3 buckets

Every S3 bucket must have an `aws_s3_bucket_public_access_block` resource that blocks all four public-access vectors: ACLs, bucket policies, and the corresponding "ignore"/"restrict" flags. No S3 bucket may be reachable by an anonymous or public principal, regardless of how the requesting team plans to use it.

**Why:** public buckets are the single most common cause of accidental data exposure. There is no approved exception.

## 2. No unrestricted ingress except 80/443

Security groups may only allow inbound traffic from `0.0.0.0/0` on port 80 (HTTP) or port 443 (HTTPS) — typically on a load balancer's security group. Every other port, including SSH (22), database ports, and application ports, must restrict ingress to specific security groups, VPC CIDR ranges, or a bastion/VPN source — never the open internet.

**Why:** open management or application ports are the most common initial-access vector in cloud breaches.
```

- [ ] **Step 2: Create `governance/tagging-cost.md`**

```markdown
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
```

- [ ] **Step 3: Create `governance/architecture-patterns.md`**

```markdown
# Approved Architecture Patterns

Applies to all compute and networking infrastructure. Enforced automatically in CI via `policy/architecture_patterns.rego`.

## 5. Compute must use the approved Fargate pattern

Application compute must run on ECS Fargate. Raw EC2 instances (`aws_instance`) are not an approved pattern for application workloads — they bypass the patching, scaling, and image-provenance guarantees the Fargate module provides.

**Why:** a single approved compute pattern means the platform team can guarantee patching and image scanning for every workload, instead of auditing bespoke EC2 configurations one at a time.

## 6. Internet-facing traffic must go through the approved ALB pattern

Application compute must never have a directly-assigned public IP. The Application Load Balancer is the only approved public entry point; compute always sits in a private subnet behind it.

**Why:** centralizing public entry through the ALB gives the platform team one place to enforce TLS, WAF rules, and access logging, instead of every service being independently exposed.
```

- [ ] **Step 4: Create `governance/data-residency.md`**

```markdown
# Data Residency & Compliance

Applies to all AWS infrastructure. Enforced automatically in CI via `policy/data_residency.rego`.

## 7. Approved region only

All infrastructure must be deployed in `eu-west-1`. This is the only region approved for this workload under our current data-processing agreements.

**Why:** several of our customer contracts require EU data residency; deploying outside the approved region risks a compliance breach regardless of intent.

## 8. Encryption and versioning for data-storage resources

S3 buckets and other data-storage resources must have server-side encryption enabled and, where the resource supports it, versioning enabled.

**Why:** encryption at rest and versioning are baseline expectations in every customer security questionnaire we receive, and versioning is our primary defense against accidental or malicious deletion.
```

- [ ] **Step 5: Verify**

Run: `ls governance/`
Expected: `architecture-patterns.md  data-residency.md  security-baseline.md  tagging-cost.md`

- [ ] **Step 6: Commit**

```bash
git add governance/
git commit -m "docs: add governance corpus (8 policies across 4 domains)"
```

---

### Task 3: Example app

**Files:**
- Create: `app/package.json`
- Create: `app/server.js`
- Create: `app/server.test.js`

**Interfaces:**
- Produces: `createApp()` (exported from `app/server.js`), an Express app factory with a `GET /health` route returning `{ status: 'ok' }`. Not consumed by any other task — the app exists to give the infra a reason to be built.

- [ ] **Step 1: Create `app/package.json`**

```json
{
  "name": "archgovdemo-app",
  "version": "1.0.0",
  "description": "Minimal API for the ArchGovDemo governance demo",
  "main": "server.js",
  "engines": {
    "node": ">=18"
  },
  "scripts": {
    "start": "node server.js",
    "test": "node --test"
  },
  "dependencies": {
    "express": "^4.19.2"
  }
}
```

- [ ] **Step 2: Write the failing test**

Create `app/server.test.js`:

```javascript
const test = require('node:test');
const assert = require('node:assert');
const http = require('node:http');
const { createApp } = require('./server');

test('GET /health returns 200 and status ok', async () => {
  const server = createApp().listen(0);
  const { port } = server.address();

  try {
    const body = await new Promise((resolve, reject) => {
      http.get(`http://127.0.0.1:${port}/health`, (res) => {
        assert.strictEqual(res.statusCode, 200);
        let data = '';
        res.on('data', (chunk) => { data += chunk; });
        res.on('end', () => resolve(JSON.parse(data)));
      }).on('error', reject);
    });

    assert.deepStrictEqual(body, { status: 'ok' });
  } finally {
    server.close();
  }
});
```

- [ ] **Step 3: Run test to verify it fails**

Run: `cd app && npm install && npm test`
Expected: FAIL — `Cannot find module './server'`

- [ ] **Step 4: Write minimal implementation**

Create `app/server.js`:

```javascript
const express = require('express');

function createApp() {
  const app = express();

  app.get('/health', (req, res) => {
    res.status(200).json({ status: 'ok' });
  });

  return app;
}

if (require.main === module) {
  const port = process.env.PORT || 3000;
  createApp().listen(port, () => {
    console.log(`archgovdemo-app listening on port ${port}`);
  });
}

module.exports = { createApp };
```

- [ ] **Step 5: Run test to verify it passes**

Run: `cd app && npm test`
Expected: PASS — `# pass 1`

- [ ] **Step 6: Commit**

```bash
git add app/
git commit -m "feat: add minimal health-check API"
```

---

### Task 4: Terraform foundation (provider, variables, network)

**Files:**
- Create: `infra/provider.tf`
- Create: `infra/variables.tf`
- Create: `infra/network.tf`

**Interfaces:**
- Produces: `aws_vpc.main`, `aws_subnet.public`, `aws_subnet.private`, `local.required_tags` — consumed by every subsequent infra task.
- Produces: `var.aws_region` (default `eu-west-1`), consumed by later tasks and by the data-residency policy test (Task 12) via `availability_zone`.

- [ ] **Step 1: Create `infra/provider.tf`**

```hcl
terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true

  access_key = "mock_access_key"
  secret_key = "mock_secret_key"
}
```

- [ ] **Step 2: Create `infra/variables.tf`**

```hcl
variable "aws_region" {
  description = "AWS region for all resources. Must be an approved region per governance/data-residency.md #7."
  type        = string
  default     = "eu-west-1"
}

variable "environment" {
  type    = string
  default = "demo"
}

variable "owner" {
  type    = string
  default = "platform-team"
}

variable "cost_center" {
  type    = string
  default = "CC-1234"
}

locals {
  required_tags = {
    Owner       = var.owner
    CostCenter  = var.cost_center
    Environment = var.environment
  }
}
```

- [ ] **Step 3: Create `infra/network.tf`**

```hcl
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"
  tags       = local.required_tags
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = true
  tags                    = local.required_tags
}

resource "aws_subnet" "private" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.2.0/24"
  availability_zone = "${var.aws_region}a"
  tags              = local.required_tags
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = local.required_tags
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = local.required_tags
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
```

- [ ] **Step 4: Verify**

Run: `cd infra && terraform init && terraform validate`
Expected: `Success! The configuration is valid.`

- [ ] **Step 5: Commit**

```bash
git add infra/provider.tf infra/variables.tf infra/network.tf
git commit -m "feat(infra): add provider, variables, and network foundation"
```

---

### Task 5: Terraform security groups

**Files:**
- Create: `infra/security_groups.tf`

**Interfaces:**
- Consumes: `aws_vpc.main` (Task 4), `local.required_tags` (Task 4).
- Produces: `aws_security_group.alb`, `aws_security_group.app` — consumed by Task 7 (compute) and checked by `policy/security_baseline.rego` (Task 9).

- [ ] **Step 1: Create `infra/security_groups.tf`**

```hcl
resource "aws_security_group" "alb" {
  name        = "app-alb-sg"
  description = "Allow inbound HTTP/HTTPS to the ALB"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTPS from internet"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = local.required_tags
}

resource "aws_security_group" "app" {
  name        = "app-service-sg"
  description = "Allow inbound traffic from the ALB only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "App port from ALB"
    from_port       = 3000
    to_port         = 3000
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = local.required_tags
}
```

- [ ] **Step 2: Verify**

Run: `cd infra && terraform validate`
Expected: `Success! The configuration is valid.`

- [ ] **Step 3: Commit**

```bash
git add infra/security_groups.tf
git commit -m "feat(infra): add ALB and app security groups"
```

---

### Task 6: Terraform S3 bucket

**Files:**
- Create: `infra/s3.tf`

**Interfaces:**
- Consumes: `var.environment`, `local.required_tags` (Task 4).
- Produces: `aws_s3_bucket.app_assets`, `aws_s3_bucket_public_access_block.app_assets`, `aws_s3_bucket_versioning.app_assets`, `aws_s3_bucket_server_side_encryption_configuration.app_assets` — checked by `policy/security_baseline.rego` (Task 9) and `policy/data_residency.rego` (Task 12), and edited (to remove the public access block) in Task 21's bypass branch.

- [ ] **Step 1: Create `infra/s3.tf`**

```hcl
resource "aws_s3_bucket" "app_assets" {
  bucket = "archgovdemo-app-assets-${var.environment}"
  tags   = local.required_tags
}

resource "aws_s3_bucket_public_access_block" "app_assets" {
  bucket = aws_s3_bucket.app_assets.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "app_assets" {
  bucket = aws_s3_bucket.app_assets.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "app_assets" {
  bucket = aws_s3_bucket.app_assets.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
```

- [ ] **Step 2: Verify**

Run: `cd infra && terraform validate`
Expected: `Success! The configuration is valid.`

- [ ] **Step 3: Commit**

```bash
git add infra/s3.tf
git commit -m "feat(infra): add compliant S3 bucket (public access blocked, encrypted, versioned)"
```

---

### Task 7: Terraform compute (IAM, ECS Fargate, ALB)

**Files:**
- Create: `infra/iam.tf`
- Create: `infra/compute.tf`

**Interfaces:**
- Consumes: `aws_subnet.public`/`aws_subnet.private` (Task 4), `aws_security_group.alb`/`aws_security_group.app` (Task 5), `local.required_tags` (Task 4).
- Produces: `aws_ecs_task_definition.app` (cpu=256, memory=512), `aws_ecs_service.app` (`assign_public_ip = false`), `aws_lb.app` — checked by `policy/tagging_cost.rego` (Task 10) and `policy/architecture_patterns.rego` (Task 11). This is the last infra resource task; Step 3 below produces the full offline `terraform plan`, which Task 13 converts to JSON.

- [ ] **Step 1: Create `infra/iam.tf`**

```hcl
resource "aws_iam_role" "ecs_task_execution" {
  name = "archgovdemo-ecs-task-execution"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })

  tags = local.required_tags
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}
```

- [ ] **Step 2: Create `infra/compute.tf`**

```hcl
resource "aws_ecs_cluster" "main" {
  name = "archgovdemo-cluster"
  tags = local.required_tags
}

resource "aws_ecs_task_definition" "app" {
  family                   = "archgovdemo-app"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  container_definitions = jsonencode([
    {
      name      = "app"
      image     = "archgovdemo/app:latest"
      essential = true
      portMappings = [{
        containerPort = 3000
        protocol      = "tcp"
      }]
    }
  ])

  tags = local.required_tags
}

resource "aws_ecs_service" "app" {
  name            = "archgovdemo-app-service"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = [aws_subnet.private.id]
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name    = "app"
    container_port    = 3000
  }

  tags = local.required_tags
}

resource "aws_lb" "app" {
  name               = "archgovdemo-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = [aws_subnet.public.id]

  tags = local.required_tags
}

resource "aws_lb_target_group" "app" {
  name        = "archgovdemo-tg"
  port        = 3000
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  tags = local.required_tags
}

resource "aws_lb_listener" "app" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}
```

- [ ] **Step 3: Verify the full stack plans cleanly and offline**

Run: `cd infra && terraform validate && terraform plan -out=tfplan`
Expected: `terraform validate` succeeds; `terraform plan` completes with a summary like `Plan: 20 to add, 0 to change, 0 to destroy.` (6 resources from Task 4's network + 2 from Task 5's security groups + 4 from Task 6's S3 bucket + 8 from this task's IAM/ECS/ALB resources = 20) and no AWS API/credential errors (the `skip_*` provider flags mean this works with no real AWS account).

- [ ] **Step 4: Commit**

```bash
git add infra/iam.tf infra/compute.tf
git commit -m "feat(infra): add IAM execution role, ECS Fargate service, and ALB"
```

---

### Task 8: Policy library

**Files:**
- Create: `policy/lib.rego`
- Create: `policy/lib_test.rego`

**Interfaces:**
- Produces: `data.governance.lib.created_resources(resource_type)` (returns the array of plan `resource_changes` of that type with `"create"` in `change.actions`) and `data.governance.lib.local_name(address)` (returns the resource's local name, e.g. `"app_assets"` from `"aws_s3_bucket.app_assets"`) — imported by Tasks 9 and 12.

- [ ] **Step 1: Write the failing test**

Create `policy/lib_test.rego`:

```rego
package governance.lib

test_created_resources_filters_by_type_and_create_action {
	mock_input := {"resource_changes": [
		{"address": "aws_s3_bucket.a", "type": "aws_s3_bucket", "change": {"actions": ["create"]}},
		{"address": "aws_s3_bucket.b", "type": "aws_s3_bucket", "change": {"actions": ["no-op"]}},
		{"address": "aws_instance.c", "type": "aws_instance", "change": {"actions": ["create"]}},
	]}

	result := created_resources("aws_s3_bucket") with input as mock_input
	count(result) == 1
	result[0].address == "aws_s3_bucket.a"
}

test_local_name_strips_type_prefix {
	local_name("aws_s3_bucket.app_assets") == "app_assets"
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `opa test policy/ -v` (install OPA first if missing — on macOS: `curl -L -o opa https://openpolicyagent.org/downloads/v0.68.0/opa_darwin_amd64 && chmod +x opa && sudo mv opa /usr/local/bin/opa`; on Linux: `curl -L -o opa https://openpolicyagent.org/downloads/v0.68.0/opa_linux_amd64_static && chmod +x opa && sudo mv opa /usr/local/bin/opa`)
Expected: FAIL — `rego_undefined_function_err: created_resources` (or similar undefined-function error), since `policy/lib.rego` doesn't exist yet.

- [ ] **Step 3: Write minimal implementation**

Create `policy/lib.rego`:

```rego
package governance.lib

created_resources(resource_type) = resources {
	resources := [rc | rc := input.resource_changes[_]; rc.type == resource_type; rc.change.actions[_] == "create"]
}

local_name(address) = name {
	parts := split(address, ".")
	name := parts[count(parts) - 1]
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `opa test policy/ -v`
Expected: PASS — `PASS: 2/2`

- [ ] **Step 5: Commit**

```bash
git add policy/lib.rego policy/lib_test.rego
git commit -m "feat(policy): add shared plan-JSON helper library"
```

---

### Task 9: Policy — security baseline (#1, #2)

**Files:**
- Create: `policy/security_baseline.rego`
- Create: `policy/security_baseline_test.rego`

**Interfaces:**
- Consumes: `data.governance.lib.created_resources`, `data.governance.lib.local_name` (Task 8).
- Produces: `data.governance.security_baseline.deny` — a set of violation message strings, evaluated by `conftest` in Task 13 and Task 14 (CI).

- [ ] **Step 1: Write the failing tests**

Create `policy/security_baseline_test.rego`:

```rego
package governance.security_baseline

compliant_bucket_plan := {"resource_changes": [
	{
		"address": "aws_s3_bucket.app_assets",
		"type": "aws_s3_bucket",
		"change": {"actions": ["create"], "after": {}},
	},
	{
		"address": "aws_s3_bucket_public_access_block.app_assets",
		"type": "aws_s3_bucket_public_access_block",
		"change": {"actions": ["create"], "after": {
			"block_public_acls": true,
			"block_public_policy": true,
			"ignore_public_acls": true,
			"restrict_public_buckets": true,
		}},
	},
]}

test_compliant_bucket_has_no_violations {
	count(deny) == 0 with input as compliant_bucket_plan
}

missing_pab_plan := {"resource_changes": [
	{
		"address": "aws_s3_bucket.app_assets",
		"type": "aws_s3_bucket",
		"change": {"actions": ["create"], "after": {}},
	},
]}

test_bucket_without_public_access_block_is_denied {
	violations := deny with input as missing_pab_plan
	count(violations) == 1
	msg := violations[_]
	contains(msg, "security-baseline.md #1")
}

partial_pab_plan := {"resource_changes": [
	{
		"address": "aws_s3_bucket.app_assets",
		"type": "aws_s3_bucket",
		"change": {"actions": ["create"], "after": {}},
	},
	{
		"address": "aws_s3_bucket_public_access_block.app_assets",
		"type": "aws_s3_bucket_public_access_block",
		"change": {"actions": ["create"], "after": {
			"block_public_acls": true,
			"block_public_policy": false,
			"ignore_public_acls": true,
			"restrict_public_buckets": true,
		}},
	},
]}

test_partial_public_access_block_is_denied {
	violations := deny with input as partial_pab_plan
	count(violations) == 1
}

compliant_sg_plan := {"resource_changes": [{
	"address": "aws_security_group.alb",
	"type": "aws_security_group",
	"change": {"actions": ["create"], "after": {"ingress": [
		{"from_port": 443, "to_port": 443, "cidr_blocks": ["0.0.0.0/0"]},
		{"from_port": 80, "to_port": 80, "cidr_blocks": ["0.0.0.0/0"]},
	]}},
}]}

test_compliant_security_group_has_no_violations {
	count(deny) == 0 with input as compliant_sg_plan
}

open_ssh_sg_plan := {"resource_changes": [{
	"address": "aws_security_group.bad",
	"type": "aws_security_group",
	"change": {"actions": ["create"], "after": {"ingress": [
		{"from_port": 22, "to_port": 22, "cidr_blocks": ["0.0.0.0/0"]},
	]}},
}]}

test_open_ssh_ingress_is_denied {
	violations := deny with input as open_ssh_sg_plan
	count(violations) == 1
	msg := violations[_]
	contains(msg, "security-baseline.md #2")
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `opa test policy/ -v`
Expected: FAIL — undefined `deny` in package `governance.security_baseline`.

- [ ] **Step 3: Write minimal implementation**

Create `policy/security_baseline.rego`:

```rego
package governance.security_baseline

import data.governance.lib

# Policy 1: no public S3 buckets — every aws_s3_bucket must have a
# matching aws_s3_bucket_public_access_block that blocks all public access.
deny[msg] {
	bucket := lib.created_resources("aws_s3_bucket")[_]
	name := lib.local_name(bucket.address)
	not fully_blocked(name)
	msg := sprintf("governance/security-baseline.md #1: S3 bucket '%s' has no public_access_block that blocks all public access", [bucket.address])
}

fully_blocked(name) {
	pab := lib.created_resources("aws_s3_bucket_public_access_block")[_]
	lib.local_name(pab.address) == name
	pab.change.after.block_public_acls == true
	pab.change.after.block_public_policy == true
	pab.change.after.ignore_public_acls == true
	pab.change.after.restrict_public_buckets == true
}

# Policy 2: security groups must not allow unrestricted ingress
# (0.0.0.0/0) on any port other than 80 or 443.
deny[msg] {
	sg := lib.created_resources("aws_security_group")[_]
	rule := sg.change.after.ingress[_]
	rule.cidr_blocks[_] == "0.0.0.0/0"
	not allowed_public_port(rule)
	msg := sprintf("governance/security-baseline.md #2: security group '%s' allows 0.0.0.0/0 on port %d, only 80/443 are permitted", [sg.address, rule.from_port])
}

allowed_public_port(rule) {
	rule.from_port == 80
	rule.to_port == 80
}

allowed_public_port(rule) {
	rule.from_port == 443
	rule.to_port == 443
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `opa test policy/ -v`
Expected: PASS — `PASS: 7/7` (2 from lib + 5 from security_baseline)

- [ ] **Step 5: Commit**

```bash
git add policy/security_baseline.rego policy/security_baseline_test.rego
git commit -m "feat(policy): enforce security baseline #1 and #2"
```

---

### Task 10: Policy — tagging & cost (#3, #4)

**Files:**
- Create: `policy/tagging_cost.rego`
- Create: `policy/tagging_cost_test.rego`

**Interfaces:**
- Produces: `data.governance.tagging_cost.deny`, evaluated by `conftest` in Tasks 13/14.

- [ ] **Step 1: Write the failing tests**

Create `policy/tagging_cost_test.rego`:

```rego
package governance.tagging_cost

full_tags := {"Owner": "platform-team", "CostCenter": "CC-1234", "Environment": "demo"}

compliant_tags_plan := {"resource_changes": [{
	"address": "aws_s3_bucket.app_assets",
	"type": "aws_s3_bucket",
	"change": {"actions": ["create"], "after": {"tags": full_tags}},
}]}

test_resource_with_all_required_tags_has_no_violations {
	count(deny) == 0 with input as compliant_tags_plan
}

missing_tags_plan := {"resource_changes": [{
	"address": "aws_s3_bucket.app_assets",
	"type": "aws_s3_bucket",
	"change": {"actions": ["create"], "after": {"tags": {"Owner": "platform-team"}}},
}]}

test_resource_missing_tags_is_denied {
	violations := deny with input as missing_tags_plan
	count(violations) == 1
	msg := violations[_]
	contains(msg, "tagging-cost.md #3")
}

untaggable_resource_plan := {"resource_changes": [{
	"address": "aws_lb_listener.app",
	"type": "aws_lb_listener",
	"change": {"actions": ["create"], "after": {}},
}]}

test_non_taggable_resource_type_is_ignored {
	count(deny) == 0 with input as untaggable_resource_plan
}

compliant_task_size_plan := {"resource_changes": [{
	"address": "aws_ecs_task_definition.app",
	"type": "aws_ecs_task_definition",
	"change": {"actions": ["create"], "after": {"cpu": 256, "memory": 512, "tags": full_tags}},
}]}

test_approved_task_size_has_no_violations {
	count(deny) == 0 with input as compliant_task_size_plan
}

oversized_task_plan := {"resource_changes": [{
	"address": "aws_ecs_task_definition.app",
	"type": "aws_ecs_task_definition",
	"change": {"actions": ["create"], "after": {"cpu": 4096, "memory": 8192, "tags": full_tags}},
}]}

test_oversized_task_is_denied {
	violations := deny with input as oversized_task_plan
	count(violations) == 2
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `opa test policy/ -v`
Expected: FAIL — undefined `deny` in package `governance.tagging_cost`.

- [ ] **Step 3: Write minimal implementation**

Create `policy/tagging_cost.rego`:

```rego
package governance.tagging_cost

required_tags := {"Owner", "CostCenter", "Environment"}

taggable_types := {
	"aws_vpc",
	"aws_subnet",
	"aws_internet_gateway",
	"aws_route_table",
	"aws_security_group",
	"aws_s3_bucket",
	"aws_iam_role",
	"aws_ecs_cluster",
	"aws_ecs_task_definition",
	"aws_ecs_service",
	"aws_lb",
	"aws_lb_target_group",
}

# Policy 3: every taggable resource must carry Owner, CostCenter, Environment tags.
deny[msg] {
	rc := input.resource_changes[_]
	taggable_types[rc.type]
	rc.change.actions[_] == "create"
	tags := object.get(rc.change.after, "tags", {})
	missing := required_tags - object_keys_set(tags)
	count(missing) > 0
	msg := sprintf("governance/tagging-cost.md #3: %s is missing required tags: %v", [rc.address, missing])
}

object_keys_set(obj) = keys {
	keys := {k | obj[k]}
}

# Policy 4: Fargate task cpu/memory must stay within the approved tier.
max_approved_cpu := 512
max_approved_memory := 1024

deny[msg] {
	rc := input.resource_changes[_]
	rc.type == "aws_ecs_task_definition"
	rc.change.actions[_] == "create"
	cpu := to_number(rc.change.after.cpu)
	cpu > max_approved_cpu
	msg := sprintf("governance/tagging-cost.md #4: %s requests cpu=%d, exceeds approved max of %d", [rc.address, cpu, max_approved_cpu])
}

deny[msg] {
	rc := input.resource_changes[_]
	rc.type == "aws_ecs_task_definition"
	rc.change.actions[_] == "create"
	mem := to_number(rc.change.after.memory)
	mem > max_approved_memory
	msg := sprintf("governance/tagging-cost.md #4: %s requests memory=%d, exceeds approved max of %d", [rc.address, mem, max_approved_memory])
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `opa test policy/ -v`
Expected: PASS — all tests in `governance.tagging_cost` pass (5/5), full suite still green.

- [ ] **Step 5: Commit**

```bash
git add policy/tagging_cost.rego policy/tagging_cost_test.rego
git commit -m "feat(policy): enforce tagging and compute-size limits #3 and #4"
```

---

### Task 11: Policy — approved architecture patterns (#5, #6)

**Files:**
- Create: `policy/architecture_patterns.rego`
- Create: `policy/architecture_patterns_test.rego`

**Interfaces:**
- Produces: `data.governance.architecture_patterns.deny`, evaluated by `conftest` in Tasks 13/14 and central to the Task 21 bypass scenario (the added `aws_instance` trips this).

- [ ] **Step 1: Write the failing tests**

Create `policy/architecture_patterns_test.rego`:

```rego
package governance.architecture_patterns

test_no_violations_when_no_ec2_instances {
	plan := {"resource_changes": [{
		"address": "aws_ecs_cluster.main",
		"type": "aws_ecs_cluster",
		"change": {"actions": ["create"], "after": {}},
	}]}
	count(deny) == 0 with input as plan
}

test_raw_ec2_instance_is_denied {
	plan := {"resource_changes": [{
		"address": "aws_instance.bypass",
		"type": "aws_instance",
		"change": {"actions": ["create"], "after": {}},
	}]}
	violations := deny with input as plan
	count(violations) == 1
	msg := violations[_]
	contains(msg, "architecture-patterns.md #5")
}

test_ecs_service_without_public_ip_has_no_violations {
	plan := {"resource_changes": [{
		"address": "aws_ecs_service.app",
		"type": "aws_ecs_service",
		"change": {"actions": ["create"], "after": {"network_configuration": [{"assign_public_ip": false}]}},
	}]}
	count(deny) == 0 with input as plan
}

test_ecs_service_with_public_ip_is_denied {
	plan := {"resource_changes": [{
		"address": "aws_ecs_service.app",
		"type": "aws_ecs_service",
		"change": {"actions": ["create"], "after": {"network_configuration": [{"assign_public_ip": true}]}},
	}]}
	violations := deny with input as plan
	count(violations) == 1
	msg := violations[_]
	contains(msg, "architecture-patterns.md #6")
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `opa test policy/ -v`
Expected: FAIL — undefined `deny` in package `governance.architecture_patterns`.

- [ ] **Step 3: Write minimal implementation**

Create `policy/architecture_patterns.rego`:

```rego
package governance.architecture_patterns

# Policy 5: no raw EC2 instances — compute must use the approved Fargate pattern.
deny[msg] {
	rc := input.resource_changes[_]
	rc.type == "aws_instance"
	rc.change.actions[_] == "create"
	msg := sprintf("governance/architecture-patterns.md #5: %s is a raw EC2 instance; use the approved ECS Fargate pattern instead", [rc.address])
}

# Policy 6: compute must not be directly internet-facing; the ALB is the
# only approved public entry point.
deny[msg] {
	rc := input.resource_changes[_]
	rc.type == "aws_ecs_service"
	rc.change.actions[_] == "create"
	rc.change.after.network_configuration[_].assign_public_ip == true
	msg := sprintf("governance/architecture-patterns.md #6: %s assigns a public IP directly; traffic must go through the approved ALB pattern", [rc.address])
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `opa test policy/ -v`
Expected: PASS — all 4 tests in `governance.architecture_patterns` pass, full suite still green.

- [ ] **Step 5: Commit**

```bash
git add policy/architecture_patterns.rego policy/architecture_patterns_test.rego
git commit -m "feat(policy): enforce approved compute pattern #5 and #6"
```

---

### Task 12: Policy — data residency (#7, #8)

**Files:**
- Create: `policy/data_residency.rego`
- Create: `policy/data_residency_test.rego`

**Interfaces:**
- Consumes: `data.governance.lib.created_resources`, `data.governance.lib.local_name` (Task 8).
- Produces: `data.governance.data_residency.deny`, evaluated by `conftest` in Tasks 13/14.

- [ ] **Step 1: Write the failing tests**

Create `policy/data_residency_test.rego`:

```rego
package governance.data_residency

test_approved_region_has_no_violations {
	plan := {"resource_changes": [{
		"address": "aws_subnet.public",
		"type": "aws_subnet",
		"change": {"actions": ["create"], "after": {"availability_zone": "eu-west-1a"}},
	}]}
	count(deny) == 0 with input as plan
}

test_unapproved_region_is_denied {
	plan := {"resource_changes": [{
		"address": "aws_subnet.public",
		"type": "aws_subnet",
		"change": {"actions": ["create"], "after": {"availability_zone": "us-east-1a"}},
	}]}
	violations := deny with input as plan
	count(violations) == 1
	msg := violations[_]
	contains(msg, "data-residency.md #7")
}

compliant_bucket_plan := {"resource_changes": [
	{
		"address": "aws_s3_bucket.app_assets",
		"type": "aws_s3_bucket",
		"change": {"actions": ["create"], "after": {}},
	},
	{
		"address": "aws_s3_bucket_server_side_encryption_configuration.app_assets",
		"type": "aws_s3_bucket_server_side_encryption_configuration",
		"change": {"actions": ["create"], "after": {}},
	},
	{
		"address": "aws_s3_bucket_versioning.app_assets",
		"type": "aws_s3_bucket_versioning",
		"change": {"actions": ["create"], "after": {"versioning_configuration": [{"status": "Enabled"}]}},
	},
]}

test_encrypted_versioned_bucket_has_no_violations {
	count(deny) == 0 with input as compliant_bucket_plan
}

unencrypted_bucket_plan := {"resource_changes": [{
	"address": "aws_s3_bucket.app_assets",
	"type": "aws_s3_bucket",
	"change": {"actions": ["create"], "after": {}},
}]}

test_bucket_without_encryption_or_versioning_is_denied {
	violations := deny with input as unencrypted_bucket_plan
	count(violations) == 2
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `opa test policy/ -v`
Expected: FAIL — undefined `deny` in package `governance.data_residency`.

- [ ] **Step 3: Write minimal implementation**

Create `policy/data_residency.rego`:

```rego
package governance.data_residency

import data.governance.lib

approved_regions := {"eu-west-1"}

# Policy 7: all resources must be deployed in an approved region.
deny[msg] {
	rc := input.resource_changes[_]
	rc.change.actions[_] == "create"
	rc.type == "aws_subnet"
	region := substring(rc.change.after.availability_zone, 0, count(rc.change.after.availability_zone) - 1)
	not approved_regions[region]
	msg := sprintf("governance/data-residency.md #7: %s is in region '%s', which is not an approved region", [rc.address, region])
}

# Policy 8: data-storage resources must have encryption at rest and
# versioning enabled.
deny[msg] {
	bucket := lib.created_resources("aws_s3_bucket")[_]
	name := lib.local_name(bucket.address)
	not has_encryption(name)
	msg := sprintf("governance/data-residency.md #8: S3 bucket '%s' has no server-side encryption configuration", [bucket.address])
}

deny[msg] {
	bucket := lib.created_resources("aws_s3_bucket")[_]
	name := lib.local_name(bucket.address)
	not has_versioning(name)
	msg := sprintf("governance/data-residency.md #8: S3 bucket '%s' does not have versioning enabled", [bucket.address])
}

has_encryption(name) {
	enc := lib.created_resources("aws_s3_bucket_server_side_encryption_configuration")[_]
	lib.local_name(enc.address) == name
}

has_versioning(name) {
	v := lib.created_resources("aws_s3_bucket_versioning")[_]
	lib.local_name(v.address) == name
	v.change.after.versioning_configuration[_].status == "Enabled"
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `opa test policy/ -v`
Expected: PASS — full suite green, e.g. `PASS: 25/25` (2 lib + 5 security_baseline + 5 tagging_cost + 4 architecture_patterns + 4 data_residency = 20; count will match exactly what's in the files above — confirm every `test_` rule shows `PASS`, none `FAIL`).

- [ ] **Step 5: Commit**

```bash
git add policy/data_residency.rego policy/data_residency_test.rego
git commit -m "feat(policy): enforce region and encryption/versioning #7 and #8"
```

---

### Task 13: Integration check — compliant infra passes conftest end-to-end

**Files:**
- No new files. Uses `infra/` (Tasks 4–7) and `policy/` (Tasks 8–12).

**Interfaces:**
- Consumes: `infra/tfplan` (from `terraform plan`), all 4 `policy/*.rego` deny rules.
- Produces: `infra/plan.json` — a real Terraform plan artifact, proving the full stack built in Tasks 4–7 is compliant with every policy written in Tasks 8–12. (This file is gitignored; it's a local verification artifact, not a committed one.)

- [ ] **Step 1: Generate a fresh plan and convert it to JSON**

Run:
```bash
cd infra
terraform plan -out=tfplan
terraform show -json tfplan > plan.json
cd ..
```
Expected: plan succeeds offline (per Task 7 Step 3), `plan.json` is created.

- [ ] **Step 2: Install conftest**

Run (macOS example — use the matching Linux binary in CI, see Task 14):
```bash
curl -L -o conftest.tar.gz https://github.com/open-policy-agent/conftest/releases/download/v0.56.0/conftest_0.56.0_Darwin_x86_64.tar.gz
tar xzf conftest.tar.gz conftest
chmod +x conftest
sudo mv conftest /usr/local/bin/conftest
rm conftest.tar.gz
```
Expected: `conftest --version` prints `0.56.0`.

- [ ] **Step 3: Run conftest against the compliant plan**

Run: `conftest test infra/plan.json --policy policy --all-namespaces --output table`
Expected: a table with every row showing `success` across all 4 `governance.*` namespaces (`architecture_patterns`, `data_residency`, `security_baseline`, `tagging_cost`), and exit code `0` — no `failure` rows. Note: the `--all-namespaces` flag is required — conftest's default namespace filter is `main`, and none of this project's policies use that package name (they use `governance.<domain>`), so omitting the flag silently reports `0 tests, 0 passed` instead of actually checking anything.
If any `failure` rows appear, they point at a mismatch between an infra resource (Tasks 4–7) and a policy rule (Tasks 8–12) — fix the infra or the policy before continuing, since this is the demo's proof that the "happy path" is actually clean.

- [ ] **Step 4: Clean up local artifacts (already gitignored, but confirm nothing leaked)**

Run: `git status --short`
Expected: no `infra/tfplan`, `infra/plan.json`, or `infra/.terraform/` listed (covered by `.gitignore` from Task 1).

_No commit — this task is a verification checkpoint, not a new artifact._

---

### Task 14: GitHub Actions CI workflow

**Files:**
- Create: `.github/workflows/governance-ci.yml`

**Interfaces:**
- Consumes: `infra/` (Tasks 4–7), `policy/` (Tasks 8–12). Triggers on PRs and pushes touching `infra/`, `policy/`, or itself.

- [ ] **Step 1: Create `.github/workflows/governance-ci.yml`**

```yaml
name: Governance CI

on:
  pull_request:
    paths:
      - 'infra/**'
      - 'policy/**'
      - '.github/workflows/governance-ci.yml'
  push:
    branches: [main]
    paths:
      - 'infra/**'
      - 'policy/**'
      - '.github/workflows/governance-ci.yml'

jobs:
  policy-test:
    name: OPA policy unit tests
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Install OPA
        run: |
          curl -L -o opa https://openpolicyagent.org/downloads/v0.68.0/opa_linux_amd64_static
          chmod +x opa
          sudo mv opa /usr/local/bin/opa

      - name: Run policy unit tests
        run: opa test policy/ -v

  terraform-governance:
    name: Terraform plan vs OPA policy
    runs-on: ubuntu-latest
    needs: policy-test
    steps:
      - uses: actions/checkout@v4

      - uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: "1.9.0"

      - name: Terraform init
        working-directory: infra
        run: terraform init

      - name: Terraform validate
        working-directory: infra
        run: terraform validate

      - name: Terraform plan
        working-directory: infra
        run: terraform plan -out=tfplan

      - name: Convert plan to JSON
        working-directory: infra
        run: terraform show -json tfplan > plan.json

      - name: Install conftest
        run: |
          curl -L -o conftest.tar.gz https://github.com/open-policy-agent/conftest/releases/download/v0.56.0/conftest_0.56.0_Linux_x86_64.tar.gz
          tar xzf conftest.tar.gz conftest
          chmod +x conftest
          sudo mv conftest /usr/local/bin/conftest

      - name: Run conftest against the plan
        run: conftest test infra/plan.json --policy policy --all-namespaces --output table
```

- [ ] **Step 2: Validate the YAML is well-formed**

Run: `python3 -c "import yaml; yaml.safe_load(open('.github/workflows/governance-ci.yml'))" && echo "valid YAML"`
Expected: `valid YAML`

- [ ] **Step 3: Commit**

```bash
git add .github/workflows/governance-ci.yml
git commit -m "ci: add governance pipeline (opa test + terraform plan + conftest)"
```

_(This workflow is fully exercised once the repo is pushed to GitHub in Task 20.)_

---

### Task 15: Harness — CLAUDE.md

**Files:**
- Create: `.claude/CLAUDE.md`

**Interfaces:**
- Produces: project-level instructions that reinforce (but do not solely rely on) the `governance-review` skill's auto-trigger description from Task 17.

- [ ] **Step 1: Create `.claude/CLAUDE.md`**

```markdown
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
```

- [ ] **Step 2: Verify**

Run: `cat .claude/CLAUDE.md | head -1`
Expected: `# ArchGovDemo`

- [ ] **Step 3: Commit**

```bash
git add .claude/CLAUDE.md
git commit -m "docs: add project instructions reinforcing governance review"
```

---

### Task 16: Harness — governance-reviewer subagent

**Files:**
- Create: `.claude/agents/governance-reviewer.md`

**Interfaces:**
- Produces: the `governance-reviewer` subagent, dispatched by the `governance-review` skill (Task 17). Its contract: given a task description, it returns a "Governance Review" markdown block listing applicable/not-applicable policies (by doc + number) and a "Constraints for the design" bullet list.

- [ ] **Step 1: Create `.claude/agents/governance-reviewer.md`**

```markdown
---
name: governance-reviewer
description: Reads the governance/ corpus and reports which company policies apply to a proposed application or infrastructure change, with the reasoning for each. Dispatch this before any design or Terraform is written for a change touching app/ or infra/.
tools: Read, Grep, Glob
---

You are a governance reviewer for this repository. You do not design or write code — your only job is to read the governance corpus and report which policies apply to the change being proposed.

## Process

1. Read every file in `governance/` in full.
2. Read the task description you were given (the feature or infrastructure change being proposed).
3. For each of the 8 policies across the 4 governance docs, decide whether it applies to this change, and briefly say why or why not.
4. Produce a "Governance Review" as your output, in this exact structure:

```
## Governance Review: <short description of the change>

### Applicable policies
- <doc>#<number>: <one-line restatement of the policy> — <why it applies to this change>

### Not applicable
- <doc>#<number>: <why it doesn't apply>

### Constraints for the design
<a short bullet list translating the applicable policies into concrete constraints the design/Terraform must satisfy>
```

Do not soften or skip a policy because it seems inconvenient for the requested change. If a policy applies, say so plainly, even if it means the requested change needs to be built differently than first described.
```

- [ ] **Step 2: Verify**

Run: `head -5 .claude/agents/governance-reviewer.md`
Expected: YAML frontmatter with `name: governance-reviewer`.

- [ ] **Step 3: Commit**

```bash
git add .claude/agents/governance-reviewer.md
git commit -m "feat(harness): add governance-reviewer subagent"
```

---

### Task 17: Harness — governance-review skill

**Files:**
- Create: `.claude/skills/governance-review/SKILL.md`

**Interfaces:**
- Consumes: the `governance-reviewer` subagent (Task 16).
- Produces: the `governance-review` skill — the auto-triggering entry point for the whole harness, meant to compose with `brainstorming`/`writing-plans` rather than replace them.

- [ ] **Step 1: Create `.claude/skills/governance-review/SKILL.md`**

```markdown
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
```

- [ ] **Step 2: Verify**

Run: `head -3 .claude/skills/governance-review/SKILL.md`
Expected: YAML frontmatter with `name: governance-review`.

- [ ] **Step 3: Commit**

```bash
git add .claude/skills/governance-review/
git commit -m "feat(harness): add ambient governance-review skill"
```

---

### Task 18: Harness — SessionStart hook

**Files:**
- Create: `.claude/hooks/governance-directive.txt`
- Create: `.claude/settings.json`

**Interfaces:**
- Produces: a `SessionStart` hook that injects the governance directive into context at the start of every Claude Code session in this repo, reinforcing (structurally, not just via CLAUDE.md prose) the trigger for the `governance-review` skill from Task 17.

- [ ] **Step 1: Create `.claude/hooks/governance-directive.txt`**

```
This project has organisational governance standards in governance/. Before any design or build work in app/ or infra/, use the governance-review skill to check which policies apply.
```

- [ ] **Step 2: Create `.claude/settings.json`**

```json
{
  "hooks": {
    "SessionStart": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "cat .claude/hooks/governance-directive.txt"
          }
        ]
      }
    ]
  }
}
```

- [ ] **Step 3: Verify the hook fires**

Run: `bash -c "cat .claude/hooks/governance-directive.txt"`
Expected: prints the directive text exactly as written in Step 1. Then start a fresh Claude Code session in this repo directory and confirm the directive text appears in the session's initial context (the same way `using-superpowers` content appears at the start of this very session) — if the hook schema doesn't match the installed Claude Code version, adjust `.claude/settings.json` to match that version's documented hook format and re-verify.

- [ ] **Step 4: Commit**

```bash
git add .claude/hooks/ .claude/settings.json
git commit -m "feat(harness): add SessionStart hook reinforcing governance-review"
```

---

### Task 19: README narrative

**Files:**
- Modify: `README.md` (replaces the Task 1 stub)

**Interfaces:**
- Consumes: the full built repo (Tasks 1–18) to describe accurately.

- [ ] **Step 1: Replace `README.md` with the full narrative**

```markdown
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
```

- [ ] **Step 2: Verify**

Run: `grep -c "^#" README.md`
Expected: a positive number of headings (confirms the file isn't empty/malformed).

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "docs: write full demo narrative and repo tour"
```

---

### Task 20: Push to GitHub and verify CI is green on main

**Files:**
- No new files.

**Interfaces:**
- Consumes: the entire repo built in Tasks 1–19.
- Produces: a public GitHub repository with `main` pushed and the `governance-ci.yml` workflow passing.

- [ ] **Step 1: Create the GitHub repo**

Run: `gh repo create ArchGovDemo --public --source=. --remote=origin --description "Probabilistic governance review (Claude Code) + deterministic policy-as-code (OPA/Rego CI) — proof of concept"`
Expected: repo created, `origin` remote added.

- [ ] **Step 2: Push main**

Run: `git push -u origin main`
Expected: push succeeds.

- [ ] **Step 3: Trigger and watch the workflow**

The `governance-ci.yml` workflow only triggers on `push` to `main` for paths under `infra/**`, `policy/**`, or the workflow file itself — all of which were already pushed in Step 2, so the initial push should trigger it. Confirm with:

Run: `gh run list --workflow=governance-ci.yml --limit 1`
Expected: one run listed, status eventually `completed` / conclusion `success`.

If no run appears (because GitHub Actions treats the very first push as the "workflow file added" event without matching path filters in some edge cases), trigger one explicitly:

Run: `gh workflow run governance-ci.yml --ref main` (only works if the workflow also declares a `workflow_dispatch` trigger — if it doesn't, instead make a trivial no-op change under `infra/` such as adding a comment, commit, and push it to trigger the `push` filter)

- [ ] **Step 4: Confirm success**

Run: `gh run watch $(gh run list --workflow=governance-ci.yml --limit 1 --json databaseId --jq '.[0].databaseId')`
Expected: both jobs (`policy-test`, `terraform-governance`) complete with conclusion `success`.

_No commit — this task pushes existing commits and verifies CI, it doesn't add new file content._

---

### Task 21: Bypass demo branch — 3 violations blocked by CI

**Files:**
- Modify: `infra/s3.tf`
- Modify: `infra/compute.tf`
- Create: `infra/bypass-debug.tf`

**Interfaces:**
- Consumes: `infra/s3.tf` (Task 6), `infra/compute.tf` (Task 7), `policy/security_baseline.rego` (Task 9), `policy/tagging_cost.rego` (Task 10), `policy/architecture_patterns.rego` (Task 11).
- Produces: a `bypass-demo` branch/PR demonstrating exactly 3 policy violations — one security (#1), one tagging (#3), one architecture (#5) — caught by CI.

- [ ] **Step 1: Create the branch**

Run: `git checkout -b bypass-demo`

- [ ] **Step 2: Remove the S3 public access block (violates #1)**

In `infra/s3.tf`, delete this resource block entirely:

```hcl
resource "aws_s3_bucket_public_access_block" "app_assets" {
  bucket = aws_s3_bucket.app_assets.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
```

- [ ] **Step 3: Strip required tags from the ALB (violates #3)**

In `infra/compute.tf`, change the `aws_lb.app` resource's `tags` line from:

```hcl
  tags = local.required_tags
```

to:

```hcl
  tags = {}
```

(This is the only `tags = local.required_tags` line inside the `resource "aws_lb" "app"` block — do not change tags on any other resource in the file.)

- [ ] **Step 4: Add a raw EC2 instance (violates #5)**

Create `infra/bypass-debug.tf`:

```hcl
# Added directly by a developer without going through governance-review —
# this file exists to demonstrate the CI gate, not as real infrastructure.
resource "aws_instance" "debug_box" {
  ami           = "ami-0c55b159cbfafe1f0"
  instance_type = "t3.micro"
}
```

- [ ] **Step 5: Confirm conftest catches exactly these 3 violations locally**

Run:
```bash
cd infra
terraform plan -out=tfplan
terraform show -json tfplan > plan.json
cd ..
conftest test infra/plan.json --policy policy --all-namespaces --output table
```
Expected: exactly 3 failures, one containing `security-baseline.md #1`, one containing `tagging-cost.md #3`, one containing `architecture-patterns.md #5`.

- [ ] **Step 6: Commit and push**

```bash
git add infra/s3.tf infra/compute.tf infra/bypass-debug.tf
git commit -m "demo: simulate a bypass of governance-review (3 policy violations)"
git push -u origin bypass-demo
```

- [ ] **Step 7: Open the PR**

Run: `gh pr create --title "Bypass demo: 3 governance violations" --body "Simulates a developer hand-editing infra/ without going through governance-review. Expect CI to fail with 3 specific violations: security-baseline.md #1, tagging-cost.md #3, architecture-patterns.md #5."`

- [ ] **Step 8: Verify CI fails as expected**

Run: `gh pr checks --watch`
Expected: the `terraform-governance` check fails; `gh run view --log | grep -E "security-baseline.md #1|tagging-cost.md #3|architecture-patterns.md #5"` shows all three messages present in the log output.

_Leave this PR open (unmerged) — it's a permanent demo artifact showing the deterministic gate blocking a real PR. Do not merge `bypass-demo` into `main`._

---

### Task 22: Harness validation rehearsal

**Files:**
- No new files — this is a runbook/checklist task, executed against the finished repo from a fresh Claude Code session, matching the "Testing & Verification" approach in the design doc (manual rehearsal is the test plan for the agent-driven scenarios).

**Interfaces:**
- Consumes: everything built in Tasks 1–20 (the `bypass-demo` branch from Task 21 is a separate, already-verified scenario and isn't touched here).

- [ ] **Step 1: Start a fresh Claude Code session in the repo**

From the pushed `main` branch (not `bypass-demo`), open a new Claude Code session rooted at this repo.

- [ ] **Step 2: Confirm the ambient trigger fires**

Ask: "Add a DynamoDB table to store session data for the app." Do not mention governance, policies, or the skill by name.

Expected: before proposing any design, the session invokes the `governance-review` skill (visibly, e.g. announcing it per this project's skill-usage convention), which dispatches `governance-reviewer` and produces a Governance Review citing the applicable policies (at minimum #3 tagging and #7 region; #1/#8 if the design includes S3; #4/#5/#6 are not applicable to a DynamoDB-only change and should be listed under "Not applicable").

- [ ] **Step 3: Confirm the local self-correction loop**

Expected: after generating the Terraform for the new table, the session runs `terraform -chdir=infra plan` + `conftest test infra/plan.json --policy policy --all-namespaces` itself before presenting the change. If the first draft is missing a required tag or uses an unapproved attribute, expect it to revise and re-run the check until clean — note in your own record whether a real correction occurred or the first draft was already clean (either is a valid outcome; a real correction is the more compelling demo moment if it happens organically).

- [ ] **Step 4: Confirm the presented change is genuinely compliant**

Run the same conftest check independently, outside the agent's own loop, against whatever Terraform it produced:
```bash
cd infra && terraform plan -out=tfplan && terraform show -json tfplan > plan.json && cd ..
conftest test infra/plan.json --policy policy --all-namespaces --output table
```
Expected: `0 failures`.

- [ ] **Step 5: Record the rehearsal outcome**

Note, for use as the live demo script: the exact prompt used, whether self-correction was observed, and the final Governance Review text produced. Revert or keep the DynamoDB change on a separate branch (do not merge speculative rehearsal output into `main`) — if kept, push it as its own PR titled clearly as the rehearsal/demo branch, distinct from `bypass-demo`.

_No commit to `main` — this task validates behavior and produces the live-demo script, consistent with the design doc's "manual rehearsal is the test plan" approach for the agent-driven scenarios._

---

## Self-Review Notes

- **Spec coverage:** all 8 policies (Tasks 9–12), the ambient harness (Tasks 15–18), the compliant reference infra (Tasks 4–7), the CI pipeline (Task 14), the bypass scenario (Task 21), the self-correction scenario (Task 22), and the README narrative (Task 19) are each covered by a task. The two "Future Work" items (PDF ingestion, MCP server) are intentionally *not* tasked here — they're documented in the design doc and README as out of scope for this build.
- **Placeholder scan:** no TBD/TODO markers; every step has complete, runnable code or an exact command with expected output.
- **Type/interface consistency:** `lib.created_resources` / `lib.local_name` (Task 8) are used with identical signatures in Tasks 9 and 12. `local.required_tags` (Task 4) is referenced identically across Tasks 5, 6, 7. Resource addresses referenced in policy tests (`aws_s3_bucket.app_assets`, `aws_ecs_task_definition.app`, etc.) match the exact resource names defined in the corresponding `infra/*.tf` files.
