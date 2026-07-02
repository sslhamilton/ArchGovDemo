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
