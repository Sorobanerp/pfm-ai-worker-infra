# =============================================================================
# pfm-ai-worker-infra — Environment: dev
# FEAT-02B: Active Rollout (desired=1, min=1, max=1) with Arm64 Lambda/ECR Release
# =============================================================================
environment            = "dev"
aws_region             = "us-east-2"
compute_engine         = "lambda_arm64"
image_tag              = "dev-v1"
enable_cloudwatch_logs = false
dd_trace_sample_rate   = "0.05"
desired_count          = 1
min_capacity           = 1
max_capacity           = 1
kafka_bootstrap_servers = [
  "dc6ku5gtdmcc7383ets0.any.us-west-2.mpx.prd.cloud.redpanda.com:9092"
]
