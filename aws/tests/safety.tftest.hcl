# Checks the plan against a fake AWS: no account, no cost.
# Run: ./scripts/tofu.sh test
mock_provider "aws" {}

variables { alert_email = "test@example.com" }

run "safe_defaults" {
  command = apply

  assert {
    condition     = length(aws_security_group.server.ingress) == 0
    error_message = "The firewall lets someone in."
  }
  assert {
    condition     = aws_ebs_volume.data.encrypted && aws_instance.server.root_block_device[0].encrypted
    error_message = "A disk is not encrypted."
  }
  assert {
    condition     = aws_ebs_volume.data.final_snapshot
    error_message = "Deleting the data disk would leave no copy."
  }
  assert {
    condition     = aws_instance.server.metadata_options[0].http_tokens == "required"
    error_message = "The old, unsafe metadata service is allowed."
  }
  assert {
    condition     = length(aws_instance.server.user_data) < 16384
    error_message = "The first-boot script is too big for AWS."
  }
}

run "refuses_wrong_processor" {
  command = plan
  variables { instance_type = "t3.medium" }
  expect_failures = [var.instance_type]
}
