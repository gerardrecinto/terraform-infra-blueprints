policy "required-tags" {
  query             = "data.terraform.policies.tags.deny"
  enforcement_level = "mandatory"
  description       = "Every tagged resource names an environment, an owner and a cost center."
}

policy "no-public-access" {
  query             = "data.terraform.policies.network.deny"
  enforcement_level = "mandatory"
  description       = "Only 443 may be open to the internet."
}

policy "nonprod-instance-size" {
  query             = "data.terraform.policies.cost.deny"
  enforcement_level = "mandatory"
  description       = "Non-prod instances stay at large or smaller."
}

policy "nat-gateway-cost" {
  query             = "data.terraform.policies.cost.warn"
  enforcement_level = "advisory"
  description       = "A NAT gateway bills by the hour, so say it out loud in review."
}

policy "protect-prod-data" {
  query             = "data.terraform.policies.prod.deny"
  enforcement_level = "mandatory"
  description       = "No run may delete or replace a prod database, bucket or VPC."
}
