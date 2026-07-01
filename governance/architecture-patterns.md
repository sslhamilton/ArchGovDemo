# Approved Architecture Patterns

Applies to all compute and networking infrastructure. Enforced automatically in CI via `policy/architecture_patterns.rego`.

## 5. Compute must use the approved Fargate pattern

Application compute must run on ECS Fargate. Raw EC2 instances (`aws_instance`) are not an approved pattern for application workloads — they bypass the patching, scaling, and image-provenance guarantees the Fargate module provides.

**Why:** a single approved compute pattern means the platform team can guarantee patching and image scanning for every workload, instead of auditing bespoke EC2 configurations one at a time.

## 6. Internet-facing traffic must go through the approved ALB pattern

Application compute must never have a directly-assigned public IP. The Application Load Balancer is the only approved public entry point; compute always sits in a private subnet behind it.

**Why:** centralizing public entry through the ALB gives the platform team one place to enforce TLS, WAF rules, and access logging, instead of every service being independently exposed.
