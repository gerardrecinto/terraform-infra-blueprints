mock_provider "aws" {
  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:123456789012:log-group:/aws/opensearch/logs-dev"
    }
  }
}

variables {
  domain_name = "logs"
  environment = "dev"
  vpc_id      = "vpc-main"
  subnet_ids  = ["subnet-aaa", "subnet-bbb"]
}

run "audit_and_slow_logs_are_published" {
  command = plan

  assert {
    condition     = toset([for l in aws_opensearch_domain.this.log_publishing_options : l.log_type]) == toset(["AUDIT_LOGS", "INDEX_SLOW_LOGS", "SEARCH_SLOW_LOGS"])
    error_message = "The domain must publish audit logs next to both slow logs."
  }

  assert {
    condition     = aws_opensearch_domain.this.advanced_security_options[0].enabled
    error_message = "AWS accepts AUDIT_LOGS only with fine-grained access control."
  }
}
