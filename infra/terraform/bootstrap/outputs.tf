output "state_bucket_name" { value = aws_s3_bucket.state.id }
output "backend_access_policy" {
  description = "Policy for the existing deployment role; administrator attaches after reviewing."
  value = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = "s3:ListBucket", Resource = aws_s3_bucket.state.arn, Condition = { StringLike = { "s3:prefix" = ["freshcart/*"] } } },
    { Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject"], Resource = "${aws_s3_bucket.state.arn}/freshcart/*" },
    { Effect = "Allow", Action = "s3:DeleteObject", Resource = "${aws_s3_bucket.state.arn}/freshcart/*.tflock" }
  ] })
}
