package governance.lib

created_resources(resource_type) = resources {
	resources := [rc | rc := input.resource_changes[_]; rc.type == resource_type; rc.change.actions[_] == "create"]
}

local_name(address) = name {
	parts := split(address, ".")
	name := parts[count(parts) - 1]
}
