data "aws_partition" "current" {}

resource "aws_iam_openid_connect_provider" "hcp_terraform" {
  url            = "https://${var.hostname}"
  client_id_list = [var.audience]
}

locals {
  # Two roles per workspace. A pull request can only ever reach the plan role.
  roles = merge([
    for name, w in var.workspaces : {
      for phase in ["plan", "apply"] : "${name}-${phase}" => {
        workspace = name
        phase     = phase
        env       = w.env
        layer     = w.layer
      }
    }
  ]...)

  bucket_arn = "arn:${data.aws_partition.current.partition}:s3:::${var.organization}-*"

  # EC2 Describe and Create calls mostly take no resource, so those statements lean on the region condition.
  read_statements = {
    network = [
      { actions = ["ec2:DescribeVpcs", "ec2:DescribeVpcAttribute", "ec2:DescribeSubnets", "ec2:DescribeRouteTables", "ec2:DescribeSecurityGroups", "ec2:DescribeNetworkAcls", "ec2:DescribeTags"], resources = ["*"] },
    ]
    service = [
      { actions = ["ec2:DescribeSecurityGroups", "ec2:DescribeSecurityGroupRules", "ec2:DescribeNetworkInterfaces", "ec2:DescribeVpcs", "ec2:DescribeTags"], resources = ["*"] },
      { actions = ["s3:ListBucket", "s3:GetBucket*", "s3:GetEncryptionConfiguration", "s3:GetLifecycleConfiguration", "s3:GetAccelerateConfiguration", "s3:GetReplicationConfiguration"], resources = [local.bucket_arn] },
    ]
  }

  write_statements = {
    network = [
      { actions = ["ec2:CreateVpc", "ec2:DeleteVpc", "ec2:ModifyVpcAttribute", "ec2:CreateSubnet", "ec2:DeleteSubnet", "ec2:ModifySubnetAttribute", "ec2:CreateTags", "ec2:DeleteTags"], resources = ["*"] },
    ]
    service = [
      { actions = ["ec2:CreateSecurityGroup", "ec2:DeleteSecurityGroup", "ec2:AuthorizeSecurityGroupIngress", "ec2:RevokeSecurityGroupIngress", "ec2:RevokeSecurityGroupEgress", "ec2:CreateTags", "ec2:DeleteTags"], resources = ["*"] },
      { actions = ["s3:CreateBucket", "s3:DeleteBucket", "s3:PutBucketTagging", "s3:PutBucketVersioning", "s3:PutBucketPublicAccessBlock", "s3:PutEncryptionConfiguration", "s3:PutLifecycleConfiguration"], resources = [local.bucket_arn] },
    ]
  }

  statements = {
    for k, r in local.roles : k => concat(
      local.read_statements[r.layer],
      r.phase == "apply" ? local.write_statements[r.layer] : []
    )
  }
}

data "aws_iam_policy_document" "trust" {
  for_each = local.roles

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.hcp_terraform.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${var.hostname}:aud"
      values   = [var.audience]
    }

    condition {
      test     = "StringEquals"
      variable = "${var.hostname}:sub"
      values   = ["organization:${var.organization}:project:${var.project_name}:workspace:${each.value.workspace}:run_phase:${each.value.phase}"]
    }
  }
}

data "aws_iam_policy_document" "permissions" {
  for_each = local.roles

  dynamic "statement" {
    for_each = local.statements[each.key]
    content {
      actions   = statement.value.actions
      resources = statement.value.resources

      condition {
        test     = "StringEquals"
        variable = "aws:RequestedRegion"
        values   = [var.region]
      }
    }
  }
}

resource "aws_iam_role" "this" {
  for_each = local.roles

  name                 = "hcp-tf-${each.key}"
  description          = "HCP Terraform ${each.value.phase} phase for workspace ${each.value.workspace}"
  assume_role_policy   = data.aws_iam_policy_document.trust[each.key].json
  max_session_duration = 3600

  tags = {
    environment = each.value.env
    managed_by  = "hcp-terraform"
  }
}

resource "aws_iam_role_policy" "this" {
  for_each = local.roles

  name   = "workspace-access"
  role   = aws_iam_role.this[each.key].id
  policy = data.aws_iam_policy_document.permissions[each.key].json
}
