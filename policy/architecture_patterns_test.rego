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
