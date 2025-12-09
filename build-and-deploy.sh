#!/usr/bin/env bash
set -euo pipefail

############################################
# SAM ビルド & デプロイスクリプト
############################################

# 設定値（環境変数があれば優先し、なければデフォルト）
STACK_NAME="${STACK_NAME:-sam-app}"
AWS_REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-ap-northeast-1}}"
CAPABILITIES="${CAPABILITIES:-CAPABILITY_IAM CAPABILITY_NAMED_IAM}"
GUIDED_MODE="${GUIDED_MODE:-false}"

AWS_PROFILE_OPT="${AWS_PROFILE:+--profile ${AWS_PROFILE}}"

echo "=========================================="
echo "SAM Build & Deploy"
echo "=========================================="
echo ""
echo "Stack Name: ${STACK_NAME}"
echo "Region: ${AWS_REGION}"
echo "Capabilities: ${CAPABILITIES}"
echo ""

# 現在の認証情報を確認
echo "Checking AWS credentials..."
CALLER_ARN=$(aws sts get-caller-identity ${AWS_PROFILE_OPT} --query Arn --output text 2>/dev/null || echo "")
if [[ -z "${CALLER_ARN}" ]]; then
  echo "ERROR: AWS credentials not configured or invalid."
  echo "Please run 'aws configure' or set AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY"
  exit 1
fi
echo "Using credentials: ${CALLER_ARN}"
echo ""

############################################
# 1. SAM Build
############################################

echo "=========================================="
echo "Step 1: Building SAM application"
echo "=========================================="
echo ""

if ! sam build; then
  echo "ERROR: sam build failed"
  exit 1
fi

echo ""
echo "✅ Build completed successfully"
echo ""

############################################
# 2. SAM Deploy
############################################

echo "=========================================="
echo "Step 2: Deploying to AWS"
echo "=========================================="
echo ""

if [[ "${GUIDED_MODE}" == "true" ]]; then
  echo "Running in guided mode..."
  echo ""
  sam deploy --guided --capabilities ${CAPABILITIES}
else
  echo "Running deployment..."
  echo ""
  
  # samconfig.toml が存在する場合はそれを使う、なければ --guided を実行
  if [[ -f "samconfig.toml" ]]; then
    echo "Using existing samconfig.toml"
    sam deploy --capabilities ${CAPABILITIES}
  else
    echo "No samconfig.toml found. Running in guided mode..."
    sam deploy --guided --capabilities ${CAPABILITIES}
  fi
fi

if [[ $? -eq 0 ]]; then
  echo ""
  echo "=========================================="
  echo "✅ Deployment completed successfully!"
  echo "=========================================="
  echo ""
  
  # Function URL を取得して表示
  echo "Retrieving Lambda Function URL..."
  FUNCTION_URL=$(aws cloudformation describe-stacks \
    --stack-name "${STACK_NAME}" \
    --region "${AWS_REGION}" \
    ${AWS_PROFILE_OPT} \
    --query 'Stacks[0].Outputs[?OutputKey==`FunctionUrl`].OutputValue' \
    --output text 2>/dev/null || echo "")
  
  if [[ -n "${FUNCTION_URL}" ]]; then
    echo ""
    echo "Lambda Function URL: ${FUNCTION_URL}"
    echo ""
    echo "You can test the function by accessing:"
    echo "  curl ${FUNCTION_URL}"
    echo ""
  else
    echo ""
    echo "Function URL not found in stack outputs."
    echo "Check CloudFormation console for details."
    echo ""
  fi
else
  echo ""
  echo "ERROR: Deployment failed"
  exit 1
fi

