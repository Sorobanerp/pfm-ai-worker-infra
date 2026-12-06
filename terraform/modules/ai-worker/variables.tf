variable "environment" {
  description = "Target deployment environment (dev or prod)"
  type        = string
}

variable "aws_region" {
  description = "Primary AWS Region (Ohio)"
  type        = string
  default     = "us-east-2"
}

variable "compute_engine" {
  description = "Compute engine for workloads: lambda_arm64 (ADR-009) or ecs_fargate_spot"
  type        = string
  default     = "lambda_arm64"
}

variable "image_tag" {
  description = "Release version tag for Datadog Unified Service Tagging"
  type        = string
  default     = "1.36"
}

variable "desired_count" {
  description = "Scale-to-Zero Bootstrap desired task count (0 during bootstrap)"
  type        = number
  default     = 0
}

variable "min_capacity" {
  description = "Scale-to-Zero Bootstrap minimum capacity (0 during bootstrap)"
  type        = number
  default     = 0
}

variable "max_capacity" {
  description = "Scale-to-Zero Bootstrap maximum capacity (0 during bootstrap)"
  type        = number
  default     = 0
}

variable "enable_cloudwatch_logs" {
  description = "Disable AWS CloudWatch Logs by default (FinOps ADR-010)"
  type        = bool
  default     = false
}

variable "kms_master_key_arn" {
  description = "Shared KMS Master Key ARN from pfm-shared-infra"
  type        = string
}

variable "datadog_api_key_secret_arn" {
  description = "Secrets Manager ARN for Datadog API Key (ADR-010)"
  type        = string
  default     = ""
}

variable "dd_trace_sample_rate" {
  description = "Datadog APM trace sampling rate (0.05 in dev, 0.20 in prod per ADR-010)"
  type        = string
  default     = "0.05"
}

variable "kafka_secret_arn" {
  description = "Secrets Manager ARN for Redpanda Serverless Kafka credentials"
  type        = string
  default     = ""
}

variable "kafka_lambda_sasl_secret_arn" {
  description = "Secrets Manager ARN for Lambda ESM SASL_SCRAM_256_AUTH ({username, password})"
  type        = string
  default     = ""
}

variable "kafka_bootstrap_servers" {
  description = "Redpanda Serverless Kafka bootstrap servers (host:port) for Self-Managed Kafka ESM"
  type        = list(string)
  default     = []
}

variable "datadog_extension_layer_arn" {
  description = "Datadog Lambda Extension Arm64 Layer ARN for native log shipping to us3.datadoghq.com"
  type        = string
  default     = "arn:aws:lambda:us-east-2:464622532012:layer:Datadog-Extension-ARM:67"
}

variable "datadog_python_layer_arn" {
  description = "Datadog Python 3.12 Arm64 APM Wrapper Layer ARN"
  type        = string
  default     = "arn:aws:lambda:us-east-2:464622532012:layer:Datadog-Python312-ARM:115"
}

variable "otel_credentials_secret_arn" {
  description = "Secrets Manager ARN for Grafana Cloud Free Forever OTLP credentials (ADR-010)"
  type        = string
  default     = ""
}
