mock_provider "aws" {}
variables {
  aws_account_id      = "123456789012"
  deployment_role_arn = "arn:aws:iam::123456789012:role/test-deployer"
  state_bucket_name   = "freshcart-tfstate-test-123456789012"
}
run "state_security" {
  command = plan
  assert {
    condition     = aws_s3_bucket_public_access_block.state.block_public_policy && aws_s3_bucket_public_access_block.state.restrict_public_buckets && !aws_s3_bucket.state.force_destroy
    error_message = "State must be private and protected from accidental deletion."
  }
  assert {
    condition     = one(aws_s3_bucket_versioning.state.versioning_configuration).status == "Enabled"
    error_message = "State versioning is required for recovery."
  }
}
