package terraform.policies.prod

import rego.v1

stateful := {"aws_db_instance", "aws_rds_cluster", "aws_s3_bucket", "aws_dynamodb_table", "aws_vpc"}

deny contains msg if {
	endswith(input.run.workspace.name, "-prod")
	some r in input.plan.resource_changes
	r.type in stateful
	"delete" in r.change.actions # a replace is delete plus create, so this catches both
	msg := sprintf("%s would be deleted in prod (%s)", [r.address, concat("+", r.change.actions)])
}
