terraform {
  required_version = ">= 1.3.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project = var.project_name
      Owner   = var.owner
    }
  }
}

# Account/region helpers used to build ARNs without hard-coding them.
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ---------------------------------------------------------------------------
# IAM role for the Lambda functions
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda_role" {
  name               = "${var.project_name}-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

# Allow the Lambdas to write logs to CloudWatch.
resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# ---------------------------------------------------------------------------
# Lambda functions (zip archives built from terraform/lambda/*.py)
# ---------------------------------------------------------------------------
resource "aws_lambda_function" "validate" {
  function_name    = "${var.project_name}-validate"
  role             = aws_iam_role.lambda_role.arn
  handler          = "validate.lambda_handler"
  runtime          = var.lambda_runtime
  filename         = "${path.module}/lambda/validate.zip"
  source_code_hash = filebase64sha256("${path.module}/lambda/validate.zip")
  timeout          = 30
}

resource "aws_lambda_function" "log_metrics" {
  function_name    = "${var.project_name}-log-metrics"
  role             = aws_iam_role.lambda_role.arn
  handler          = "log_metrics.lambda_handler"
  runtime          = var.lambda_runtime
  filename         = "${path.module}/lambda/log_metrics.zip"
  source_code_hash = filebase64sha256("${path.module}/lambda/log_metrics.zip")
  timeout          = 30
}

# ---------------------------------------------------------------------------
# IAM role for the Step Function (state machine)
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "sfn_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "sfn_role" {
  name               = "${var.project_name}-sfn-role"
  assume_role_policy = data.aws_iam_policy_document.sfn_assume.json
}

# Allow the state machine to invoke the two Lambda functions.
data "aws_iam_policy_document" "sfn_invoke_lambda" {
  statement {
    effect  = "Allow"
    actions = ["lambda:InvokeFunction"]
    resources = [
      aws_lambda_function.validate.arn,
      aws_lambda_function.log_metrics.arn,
    ]
  }
}

resource "aws_iam_role_policy" "sfn_invoke_lambda" {
  name   = "${var.project_name}-sfn-invoke-lambda"
  role   = aws_iam_role.sfn_role.id
  policy = data.aws_iam_policy_document.sfn_invoke_lambda.json
}

# ---------------------------------------------------------------------------
# Step Function: ValidateData -> LogMetrics
# ---------------------------------------------------------------------------
resource "aws_sfn_state_machine" "training_pipeline" {
  name     = "${var.project_name}-training-pipeline"
  role_arn = aws_iam_role.sfn_role.arn

  definition = jsonencode({
    Comment = "Automated ML training pipeline: validate data, then log metrics."
    StartAt = "ValidateData"
    States = {
      ValidateData = {
        Type     = "Task"
        Resource = aws_lambda_function.validate.arn
        Next     = "LogMetrics"
      }
      LogMetrics = {
        Type     = "Task"
        Resource = aws_lambda_function.log_metrics.arn
        End      = true
      }
    }
  })
}

# ---------------------------------------------------------------------------
# Outputs
# ---------------------------------------------------------------------------
output "state_machine_arn" {
  description = "ARN of the Step Function. Use it in .gitlab-ci.yml / manual runs."
  value       = aws_sfn_state_machine.training_pipeline.arn
}

output "validate_lambda_arn" {
  value = aws_lambda_function.validate.arn
}

output "log_metrics_lambda_arn" {
  value = aws_lambda_function.log_metrics.arn
}
