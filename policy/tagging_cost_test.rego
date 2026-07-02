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
