#!/usr/bin/env bash
set -euo pipefail

############################################
# 設定値（環境変数があれば優先し、なければ自動推論）
############################################

# リージョン
# - 環境変数 AWS_REGION があればそれを使用
# - なければ AWS_DEFAULT_REGION を使用
# - それもなければ AWS CLI のデフォルトリージョンを取得
AWS_REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-}}"

# プロジェクト名（現在のディレクトリ名から自動生成）
PROJECT_NAME="${PROJECT_NAME:-$(basename "$(pwd)")}"

# ECR リポジトリ名
# - 環境変数 ECR_REPO_NAME があればそれを優先
# - なければ PROJECT_NAME をそのまま使う
ECR_REPO_NAME="${ECR_REPO_NAME:-${PROJECT_NAME}}"

# Lambda 関数名
# - 環境変数 LAMBDA_FUNCTION_NAME があればそれを優先
# - なければ PROJECT_NAME をそのまま使う
LAMBDA_FUNCTION_NAME="${LAMBDA_FUNCTION_NAME:-${PROJECT_NAME}}"

# Lambda 実行ロール ARN（あらかじめ作成しておく必要があります）
# - 環境変数 LAMBDA_ROLE_ARN があればそれを使用
# - なければ Lambda 実行ロール名（LAMBDA_ROLE_NAME, デフォルト: lambda-basic-execution）
#   と AWS_ACCOUNT_ID から組み立てる
LAMBDA_ROLE_ARN="${LAMBDA_ROLE_ARN:-}"
LAMBDA_ROLE_NAME="${LAMBDA_ROLE_NAME:-lambda-basic-execution}"

############################################
# 前提チェック & 自動補完
############################################

AWS_PROFILE_OPT="${AWS_PROFILE:+--profile ${AWS_PROFILE}}"

# AWS アカウント ID は、常に STS から自動取得（環境変数での指定は不要）
echo "Resolving AWS account ID via STS..."
ACCOUNT_ID="$(aws sts get-caller-identity ${AWS_PROFILE_OPT} --query Account --output text)"

if [[ -z "${ACCOUNT_ID}" ]]; then
  echo "ERROR: AWS アカウント ID を自動取得できませんでした。AWS CLI の認証情報・権限を確認してください。"
  exit 1
fi

# リージョンチェック & 自動取得
if [[ -z "${AWS_REGION}" ]]; then
  echo "INFO: 環境変数 AWS_REGION / AWS_DEFAULT_REGION が未設定のため、AWS CLI のデフォルトリージョンを取得します..."
  AWS_REGION="$(aws configure get region ${AWS_PROFILE_OPT} 2>/dev/null || echo '')"
  if [[ -z "${AWS_REGION}" ]]; then
    echo "ERROR: リージョンが特定できませんでした。以下のいずれかを設定してください:"
    echo "  - 環境変数 AWS_REGION または AWS_DEFAULT_REGION"
    echo "  - aws configure でデフォルトリージョンを設定"
    exit 1
  fi
  echo "INFO: リージョン ${AWS_REGION} を使用します。"
fi

# Lambda 実行ロール ARN 自動組み立て
if [[ -z "${LAMBDA_ROLE_ARN}" ]]; then
  LAMBDA_ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${LAMBDA_ROLE_NAME}"
  echo "INFO: LAMBDA_ROLE_ARN が未指定のため、${LAMBDA_ROLE_ARN} を仮定して利用します。"
  echo "      このロールが存在しない場合は作成するか、環境変数 LAMBDA_ROLE_ARN で明示的に指定してください。"
fi

############################################
# 1. ECR リポジトリ作成（なければ）
############################################

echo "Checking/creating ECR repository: ${ECR_REPO_NAME}"
aws ecr describe-repositories \
  --repository-names "${ECR_REPO_NAME}" \
  --region "${AWS_REGION}" \
  ${AWS_PROFILE_OPT} >/dev/null 2>&1 || \
aws ecr create-repository \
  --repository-name "${ECR_REPO_NAME}" \
  --region "${AWS_REGION}" \
  ${AWS_PROFILE_OPT} >/dev/null

ECR_URI="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPO_NAME}"

############################################
# 2. Docker build & push
############################################

echo "Logging in to ECR..."
aws ecr get-login-password --region "${AWS_REGION}" ${AWS_PROFILE_OPT} | \
  docker login --username AWS --password-stdin "${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

IMAGE_TAG="${IMAGE_TAG:-latest}"

echo "Building Docker image..."
docker build -t "${ECR_REPO_NAME}:${IMAGE_TAG}" .

echo "Tagging image..."
docker tag "${ECR_REPO_NAME}:${IMAGE_TAG}" "${ECR_URI}:${IMAGE_TAG}"

echo "Pushing image to ECR..."
docker push "${ECR_URI}:${IMAGE_TAG}"

############################################
# 3. Lambda 関数作成 or 更新
############################################

IMAGE_URI="${ECR_URI}:${IMAGE_TAG}"

echo "Checking if Lambda function exists: ${LAMBDA_FUNCTION_NAME}"
if aws lambda get-function \
  --function-name "${LAMBDA_FUNCTION_NAME}" \
  --region "${AWS_REGION}" \
  ${AWS_PROFILE_OPT} >/dev/null 2>&1; then
  echo "Updating existing Lambda function code..."
  aws lambda update-function-code \
    --function-name "${LAMBDA_FUNCTION_NAME}" \
    --image-uri "${IMAGE_URI}" \
    --region "${AWS_REGION}" \
    ${AWS_PROFILE_OPT} >/dev/null
else
  echo "Creating new Lambda function..."
  aws lambda create-function \
    --function-name "${LAMBDA_FUNCTION_NAME}" \
    --package-type Image \
    --code ImageUri="${IMAGE_URI}" \
    --role "${LAMBDA_ROLE_ARN}" \
    --timeout 900 \
    --memory-size 1024 \
    --region "${AWS_REGION}" \
    ${AWS_PROFILE_OPT} >/dev/null
fi

############################################
# 4. Function URL 作成 or 取得
############################################

echo "Checking/creating Lambda Function URL..."
if aws lambda get-function-url-config \
  --function-name "${LAMBDA_FUNCTION_NAME}" \
  --region "${AWS_REGION}" \
  ${AWS_PROFILE_OPT} >/dev/null 2>&1; then
  FUNCTION_URL=$(aws lambda get-function-url-config \
    --function-name "${LAMBDA_FUNCTION_NAME}" \
    --region "${AWS_REGION}" \
    ${AWS_PROFILE_OPT} \
    --query FunctionUrl --output text)
else
  FUNCTION_URL=$(aws lambda create-function-url-config \
    --function-name "${LAMBDA_FUNCTION_NAME}" \
    --auth-type NONE \
    --region "${AWS_REGION}" \
    ${AWS_PROFILE_OPT} \
    --query FunctionUrl --output text)
fi

echo "Lambda Function URL: ${FUNCTION_URL}"
echo "デプロイ完了。ブラウザでアクセスして動作を確認してください。"


