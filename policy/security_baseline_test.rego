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
