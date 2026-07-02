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
