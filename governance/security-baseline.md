# Security Baseline

Applies to all AWS infrastructure. Enforced automatically in CI via `policy/security_baseline.rego`.

## 1. No public S3 buckets

Every S3 bucket must have an `aws_s3_bucket_public_access_block` resource that blocks all four public-access vectors: ACLs, bucket policies, and the corresponding "ignore"/"restrict" flags. No S3 bucket may be reachable by an anonymous or public principal, regardless of how the requesting team plans to use it.

**Why:** public buckets are the single most common cause of accidental data exposure. There is no approved exception.

## 2. No unrestricted ingress except 80/443

Security groups may only allow inbound traffic from `0.0.0.0/0` on port 80 (HTTP) or port 443 (HTTPS) — typically on a load balancer's security group. Every other port, including SSH (22), database ports, and application ports, must restrict ingress to specific security groups, VPC CIDR ranges, or a bastion/VPN source — never the open internet.

**Why:** open management or application ports are the most common initial-access vector in cloud breaches.
