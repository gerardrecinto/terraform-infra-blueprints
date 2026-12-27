package terraform.policies.tags

import rego.v1

required := {"environment", "owner", "cost_center"}

# tags_all includes provider default_tags, so teams set tags once.
deny contains msg if {
	some r in input.plan.resource_changes
	r.mode == "managed"
	some action in r.change.actions
	action in {"create", "update"}
	"tags_all" in (object.keys(r.change.after) | object.keys(object.get(r.change, "after_unknown", {})))
	tags := object.get(r.change.after, "tags_all", {})
	present := {k | some k, v in tags; v != ""}
	missing := required - present
	count(missing) > 0
	msg := sprintf("%s is missing tags: %s", [r.address, concat(", ", sort(missing))])
}
