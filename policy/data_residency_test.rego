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
