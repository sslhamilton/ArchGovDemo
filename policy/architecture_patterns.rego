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
