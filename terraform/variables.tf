variable "aws_region" {
  description = "AWS region where the training automation infrastructure is deployed."
  type        = string
  default     = "eu-central-1"
}

variable "project_name" {
  description = "Prefix used for naming all resources."
  type        = string
  default     = "mlops-train-automation"
}

variable "owner" {
  description = "Owner tag applied to every resource."
  type        = string
  default     = "beztapok"
}

variable "lambda_runtime" {
  description = "Python runtime used by the Lambda functions."
  type        = string
  default     = "python3.12"
}
