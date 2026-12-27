package terraform.policies_test

import data.terraform.policies.cost
import data.terraform.policies.network
import data.terraform.policies.prod
import data.terraform.policies.tags
import rego.v1

run(workspace, type, actions, after) := {
	"run": {"workspace": {"name": workspace}},
	"plan": {"resource_changes": [{
		"address": sprintf("%s.x", [type]),
		"mode": "managed",
		"type": type,
		"change": {"actions": actions, "after": after},
	}]},
}

all_tags := {"environment": "dev", "owner": "platform", "cost_center": "1"}

test_tags_complete if count(tags.deny) == 0 with input as run("w-dev", "aws_vpc", ["create"], {"tags_all": all_tags})

test_tags_missing_names_them if {
	tags.deny == {"aws_vpc.x is missing tags: cost_center, owner"} with input as run("w-dev", "aws_vpc", ["create"], {"tags_all": {"environment": "dev"}})
}

test_tags_empty_value_is_missing if {
	count(tags.deny) == 1 with input as run("w-dev", "aws_vpc", ["create"], {"tags_all": object.union(all_tags, {"owner": ""})})
}

test_tags_skips_resources_without_tags if {
	count(tags.deny) == 0 with input as run("w-dev", "aws_s3_bucket_versioning", ["create"], {"bucket": "b"})
}

test_tags_unknown_until_apply_is_flagged if {
	base := run("w-dev", "aws_instance", ["create"], {"instance_type": "t3.micro"})
	i := json.patch(base, [{"op": "add", "path": "/plan/resource_changes/0/change/after_unknown", "value": {"tags_all": true}}])
	count(tags.deny) == 1 with input as i
}

test_delete_does_not_need_tags if count(tags.deny) == 0 with input as run("w-dev", "aws_vpc", ["delete"], null)

test_ssh_open_v4 if {
	count(network.deny) == 1 with input as run("w-dev", "aws_security_group", ["create"], {"ingress": [{"from_port": 22, "to_port": 22, "cidr_blocks": ["0.0.0.0/0"], "ipv6_cidr_blocks": null}]})
}

test_ssh_open_v6_only if {
	count(network.deny) == 1 with input as run("w-dev", "aws_security_group", ["create"], {"ingress": [{"from_port": 22, "to_port": 22, "cidr_blocks": [], "ipv6_cidr_blocks": ["::/0"]}]})
}

test_https_open_is_fine if {
	count(network.deny) == 0 with input as run("w-dev", "aws_security_group", ["create"], {"ingress": [{"from_port": 443, "to_port": 443, "cidr_blocks": ["0.0.0.0/0"]}]})
}

test_range_that_includes_443_is_not_fine if {
	count(network.deny) == 1 with input as run("w-dev", "aws_security_group", ["create"], {"ingress": [{"from_port": 0, "to_port": 65535, "cidr_blocks": ["0.0.0.0/0"]}]})
}

test_separate_rule_resource if {
	count(network.deny) == 1 with input as run("w-dev", "aws_vpc_security_group_ingress_rule", ["create"], {"from_port": 5432, "to_port": 5432, "cidr_ipv4": "0.0.0.0/0", "cidr_ipv6": null})
}

test_big_instance_in_dev if {
	count(cost.deny) == 1 with input as run("w-dev", "aws_instance", ["create"], {"instance_type": "m7i.8xlarge"})
}

test_big_instance_in_prod if {
	count(cost.deny) == 0 with input as run("w-prod", "aws_instance", ["create"], {"instance_type": "m7i.8xlarge"})
}

test_nat_warns_and_does_not_deny if {
	i := run("w-dev", "aws_nat_gateway", ["create"], {})
	count(cost.warn) == 1 with input as i
	count(cost.deny) == 0 with input as i
}

test_replace_prod_bucket if {
	count(prod.deny) == 1 with input as run("service-prod", "aws_s3_bucket", ["delete", "create"], {})
}

test_delete_dev_bucket if {
	count(prod.deny) == 0 with input as run("service-dev", "aws_s3_bucket", ["delete"], null)
}
