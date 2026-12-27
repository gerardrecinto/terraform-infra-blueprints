package terraform.policies.network

import rego.v1

anywhere := {"0.0.0.0/0", "::/0"}

deny contains msg if {
	some r in input.plan.resource_changes
	r.type == "aws_security_group"
	some rule in r.change.after.ingress
	some cidr in array.concat(ranges(rule, "cidr_blocks"), ranges(rule, "ipv6_cidr_blocks"))
	cidr in anywhere
	not https_only(rule)
	msg := sprintf("%s opens ports %d-%d to %s", [r.address, rule.from_port, rule.to_port, cidr])
}

deny contains msg if {
	some r in input.plan.resource_changes
	r.type == "aws_vpc_security_group_ingress_rule"
	some key in ["cidr_ipv4", "cidr_ipv6"]
	cidr := r.change.after[key]
	cidr in anywhere
	not https_only(r.change.after)
	msg := sprintf("%s opens a port other than 443 to %s", [r.address, cidr])
}

# A field can be present and null in plan JSON.
ranges(rule, key) := rule[key] if is_array(rule[key])

ranges(rule, key) := [] if not is_array(object.get(rule, key, null))

https_only(rule) if {
	rule.from_port == 443
	rule.to_port == 443
}
