package terraform.policies.cost

import rego.v1

small := {"nano", "micro", "small", "medium", "large"}

is_prod if endswith(input.run.workspace.name, "-prod")

deny contains msg if {
	not is_prod
	some r in input.plan.resource_changes
	r.type == "aws_instance"
	r.change.after != null
	parts := split(r.change.after.instance_type, ".")
	not parts[count(parts) - 1] in small
	msg := sprintf("%s uses %s. Non-prod stops at large", [r.address, r.change.after.instance_type])
}

warn contains msg if {
	some r in input.plan.resource_changes
	r.type == "aws_nat_gateway"
	"create" in r.change.actions
	msg := sprintf("%s adds a NAT gateway, which bills hourly and per GB", [r.address])
}
