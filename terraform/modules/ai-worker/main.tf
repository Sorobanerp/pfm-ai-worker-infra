resource "aws_secretsmanager_secret" "gemini_api_key" {
  name                    = "pfm/${var.environment}/ai-worker/gemini-api-key"
  description             = "Google Gemini API Key for Layer 3 Structured Outputs classification"
  kms_key_id              = var.kms_master_key_arn
  recovery_window_in_days = 0

  tags = {
    Environment = var.environment
    ManagedBy   = "OpenTofu"
    ADR         = "ADR-009"
  }
}

resource "aws_sqs_queue" "ai_worker_dlq" {
  name                      = "pfm-ai-worker-dlq-${var.environment}"
  kms_master_key_id         = var.kms_master_key_arn
  message_retention_seconds = 1209600

  tags = {
    Environment = var.environment
    ManagedBy   = "OpenTofu"
    ADR         = "ADR-009"
  }
}

resource "aws_cloudwatch_log_group" "lambda_logs" {
  count             = var.enable_cloudwatch_logs ? 1 : 0
  name              = "/aws/lambda/pfm-ai-worker-python-${var.environment}"
  retention_in_days = 7
  # trivy:ignore:AVD-AWS-0017 Standard CloudWatch retention when explicitly enabled
  tags = {
    Environment = var.environment
    ManagedBy   = "OpenTofu"
  }
}

resource "aws_iam_role" "lambda_role" {
  name        = "pfm-ai-worker-lambda-${var.environment}"
  description = "Least Privilege Role for pfm-ai-worker-python Lambda Arm64 (Zero PostgreSQL access per ADR-009)"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "lambda_least_privilege" {
  name = "pfm-ai-worker-lambda-policy-${var.environment}"
  role = aws_iam_role.lambda_role.id

  # trivy:ignore:AVD-AWS-0057 Scoped to secret prefix and required DLQ actions
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "CloudWatchLogsDisabledByDefault"
        Effect = "Deny"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = ["*"]
      },
      {
        Sid    = "ReadGeminiAndUpstashSecrets"
        Effect = "Allow"
        Action = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
        Resource = [
          aws_secretsmanager_secret.gemini_api_key.arn,
          "arn:aws:secretsmanager:${var.aws_region}:*:secret:pfm/*"
        ]
      },
      {
        Sid      = "KmsDecryptAndGenerateDataKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource = [var.kms_master_key_arn]
      },
      {
        Sid      = "SendToEncryptedDlq"
        Effect   = "Allow"
        Action   = ["sqs:SendMessage"]
        Resource = [aws_sqs_queue.ai_worker_dlq.arn]
      }
    ]
  })
}

data "archive_file" "lambda_stub" {
  type        = "zip"
  output_path = "${path.module}/lambda_stub.zip"

  source {
    content  = "def handler(event, context):\n    return {'statusCode': 200, 'body': 'stub'}\n"
    filename = "lambda_stub.py"
  }
}

# trivy:ignore:AVD-AWS-0066 X-Ray tracing omitted in FinOps MVP to avoid extra tracing fees
resource "aws_lambda_function" "ai_worker" {
  function_name    = "pfm-ai-worker-python-${var.environment}"
  role             = aws_iam_role.lambda_role.arn
  handler          = "src.adapter.in.lambda_handler.handler"
  runtime          = "python3.12"
  architectures    = ["arm64"]
  memory_size      = 512
  timeout          = 30
  filename         = data.archive_file.lambda_stub.output_path
  source_code_hash = data.archive_file.lambda_stub.output_base64sha256
  layers           = compact([var.datadog_extension_layer_arn, var.datadog_python_layer_arn])

  lifecycle {
    ignore_changes = [filename, source_code_hash]
  }

  dead_letter_config {
    target_arn = aws_sqs_queue.ai_worker_dlq.arn
  }

  environment {
    variables = {
      APP_ENV                     = var.environment
      CLOUDWATCH_LOGS_ENABLED     = "false"
      TX_CATEGORIZED_TOPIC        = "tx.categorized"
      KAFKA_PUBLISH_ENABLED       = "true"
      KAFKA_SECURITY_PROTOCOL     = "SASL_SSL"
      KAFKA_SASL_MECHANISM        = "SCRAM-SHA-256"
      KAFKA_CREDENTIAL_ARN        = var.kafka_secret_arn
      GEMINI_API_KEY_SECRET_ARN   = aws_secretsmanager_secret.gemini_api_key.arn
      DD_SERVICE                  = "pfm-ai-worker-python"
      DD_ENV                      = var.environment
      DD_VERSION                  = var.image_tag
      AWS_LAMBDA_EXEC_WRAPPER     = "/opt/datadog_wrapper"
      DD_TRACE_ENABLED            = "true"
      DD_LOGS_INJECTION           = "true"
      DD_SERVERLESS_LOGS_ENABLED  = "true"
      DD_TRACE_SAMPLE_RATE        = var.dd_trace_sample_rate
      DD_SITE                     = "us3.datadoghq.com"
      DD_API_KEY_SECRET_ARN       = var.datadog_api_key_secret_arn
      OTEL_EXPORTER_OTLP_ENDPOINT = "https://otel-collector.pfm.internal:4318"
      DD_CREDENTIAL_ARN           = var.datadog_api_key_secret_arn
    }
  }

  tags = {
    Environment = var.environment
    ManagedBy   = "OpenTofu"
    ADR         = "ADR-009"
  }
}

resource "aws_lambda_event_source_mapping" "redpanda_statement_extracted" {
  count             = length(var.kafka_bootstrap_servers) > 0 && var.kafka_lambda_sasl_secret_arn != "" ? 1 : 0
  function_name     = aws_lambda_function.ai_worker.arn
  topics            = ["statement.raw.extracted"]
  starting_position = "LATEST"
  batch_size        = 10
  enabled           = true

  self_managed_event_source {
    endpoints = {
      KAFKA_BOOTSTRAP_SERVERS = join(",", var.kafka_bootstrap_servers)
    }
  }

  self_managed_kafka_event_source_config {
    consumer_group_id = "pfm-ai-worker-${var.environment}-v1"
  }

  source_access_configuration {
    type = "SASL_SCRAM_256_AUTH"
    uri  = var.kafka_lambda_sasl_secret_arn
  }

  depends_on = [aws_iam_role_policy.lambda_least_privilege]
}

resource "aws_lambda_function_url" "ai_worker_webhook" {
  function_name      = aws_lambda_function.ai_worker.function_name
  authorization_type = "AWS_IAM"
}
