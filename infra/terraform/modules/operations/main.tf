resource "aws_sns_topic" "operations" {
  name = "${var.name}-operations"
}
resource "aws_sns_topic_policy" "operations" {
  arn = aws_sns_topic.operations.arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "CloudWatchAlarmsOnly", Effect = "Allow"
      Principal = { Service = "cloudwatch.amazonaws.com" }
      Action    = "sns:Publish", Resource = aws_sns_topic.operations.arn
      Condition = {
        StringEquals = { "aws:SourceAccount" = var.account_id }
        ArnLike      = { "aws:SourceArn" = "arn:aws:cloudwatch:${var.region}:${var.account_id}:alarm:${var.name}-*" }
      }
    }]
  })
}
resource "aws_sns_topic_subscription" "email" {
  for_each  = var.notification_emails
  topic_arn = aws_sns_topic.operations.arn
  protocol  = "email"
  endpoint  = each.value
}
resource "aws_cloudwatch_metric_alarm" "host" {
  for_each            = var.instance_ids
  alarm_name          = "${var.name}-${each.key}-status-check"
  alarm_description   = "Independent EC2 health signal. Planned stops are non-breaching; no automatic replacement."
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  dimensions          = { InstanceId = each.value }
  alarm_actions       = [aws_sns_topic.operations.arn]
  ok_actions          = [aws_sns_topic.operations.arn]
}
resource "aws_scheduler_schedule_group" "trial" { name = "${var.name}-trial" }
resource "aws_iam_role" "stop" {
  name = "${var.name}-scheduler-stop"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "scheduler.amazonaws.com" }, Action = "sts:AssumeRole", Condition = {
      StringEquals = { "aws:SourceAccount" = var.account_id }
      ArnEquals    = { "aws:SourceArn" = aws_scheduler_schedule_group.trial.arn }
    } }]
  })
}
resource "aws_iam_role_policy" "stop" {
  name   = "stop-only-two-demo-instances"
  role   = aws_iam_role.stop.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Action = "ec2:StopInstances", Resource = values(var.instance_arns) }] })
}
resource "aws_scheduler_schedule" "stop" {
  for_each                     = { node = "cron(0 21 * * ? *)", edge = "cron(10 21 * * ? *)" }
  name                         = "${var.name}-stop-${each.key}"
  group_name                   = aws_scheduler_schedule_group.trial.name
  schedule_expression          = each.value
  schedule_expression_timezone = "Africa/Cairo"
  end_date                     = var.trial_end
  state                        = "ENABLED"
  flexible_time_window { mode = "OFF" }
  target {
    arn      = "arn:aws:scheduler:::aws-sdk:ec2:stopInstances"
    role_arn = aws_iam_role.stop.arn
    input    = jsonencode({ InstanceIds = [var.instance_ids[each.key]] })
    retry_policy {
      maximum_event_age_in_seconds = 300
      maximum_retry_attempts       = 2
    }
  }
  depends_on = [aws_iam_role_policy.stop]
}
# Gross account-wide spend: no project-tag filter and no credit subtraction.
resource "aws_budgets_budget" "trial" {
  name         = "${var.name}-monthly-gross"
  budget_type  = "COST"
  limit_amount = "80"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"
  cost_types {
    include_credit             = false
    include_refund             = false
    include_discount           = true
    include_subscription       = true
    include_support            = true
    include_tax                = true
    include_upfront            = true
    include_recurring          = true
    include_other_subscription = true
    use_amortized              = false
    use_blended                = false
  }
  dynamic "notification" {
    for_each = toset(["40", "64", "80"])
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = tonumber(notification.value)
      threshold_type             = "ABSOLUTE_VALUE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = sort(tolist(var.notification_emails))
    }
  }
}
