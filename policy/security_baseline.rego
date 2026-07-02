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
