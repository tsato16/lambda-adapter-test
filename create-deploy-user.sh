#!/usr/bin/env bash
set -euo pipefail

############################################
# SAM デプロイ用 IAM ユーザー作成スクリプト
############################################

# 設定値（環境変数があれば優先し、なければ自動推論）
USER_NAME="${USER_NAME:-sam-deploy-user}"
POLICY_NAME="${POLICY_NAME:-sam-deploy-policy}"
CREATE_ACCESS_KEY="${CREATE_ACCESS_KEY:-true}"

AWS_PROFILE_OPT="${AWS_PROFILE:+--profile ${AWS_PROFILE}}"

# AWS アカウント ID 自動取得
echo "Resolving AWS account ID via STS..."
ACCOUNT_ID="$(aws sts get-caller-identity ${AWS_PROFILE_OPT} --query Account --output text)"

if [[ -z "${ACCOUNT_ID}" ]]; then
  echo "ERROR: AWS アカウント ID を自動取得できませんでした。AWS CLI の認証情報・権限を確認してください。"
  exit 1
fi

echo "AWS Account ID: ${ACCOUNT_ID}"

############################################
# 1. IAM ポリシー作成
############################################

echo ""
echo "Creating IAM policy: ${POLICY_NAME}"

POLICY_DOCUMENT=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "CloudFormation",
      "Effect": "Allow",
      "Action": [
        "cloudformation:CreateStack",
        "cloudformation:UpdateStack",
        "cloudformation:DeleteStack",
        "cloudformation:DescribeStacks",
        "cloudformation:DescribeStackEvents",
        "cloudformation:DescribeStackResources",
        "cloudformation:GetTemplate",
        "cloudformation:GetTemplateSummary",
        "cloudformation:ValidateTemplate",
        "cloudformation:CreateChangeSet",
        "cloudformation:DescribeChangeSet",
        "cloudformation:ExecuteChangeSet",
        "cloudformation:DeleteChangeSet",
        "cloudformation:ListStackResources"
      ],
      "Resource": "*"
    },
    {
      "Sid": "IAM",
      "Effect": "Allow",
      "Action": [
        "iam:CreateRole",
        "iam:DeleteRole",
        "iam:GetRole",
        "iam:PassRole",
        "iam:AttachRolePolicy",
        "iam:DetachRolePolicy",
        "iam:PutRolePolicy",
        "iam:DeleteRolePolicy",
        "iam:GetRolePolicy",
        "iam:CreateUser",
        "iam:DeleteUser",
        "iam:GetUser",
        "iam:PutUserPolicy",
        "iam:DeleteUserPolicy",
        "iam:GetUserPolicy",
        "iam:ListAttachedRolePolicies",
        "iam:ListRolePolicies",
        "iam:ListUserPolicies"
      ],
      "Resource": "*"
    },
    {
      "Sid": "Lambda",
      "Effect": "Allow",
      "Action": [
        "lambda:CreateFunction",
        "lambda:UpdateFunctionCode",
        "lambda:UpdateFunctionConfiguration",
        "lambda:GetFunction",
        "lambda:DeleteFunction",
        "lambda:CreateFunctionUrlConfig",
        "lambda:GetFunctionUrlConfig",
        "lambda:DeleteFunctionUrlConfig",
        "lambda:AddPermission",
        "lambda:RemovePermission",
        "lambda:GetPolicy",
        "lambda:TagResource",
        "lambda:UntagResource",
        "lambda:ListTags"
      ],
      "Resource": "*"
    },
    {
      "Sid": "ECR",
      "Effect": "Allow",
      "Action": [
        "ecr:CreateRepository",
        "ecr:DescribeRepositories",
        "ecr:GetAuthorizationToken",
        "ecr:BatchCheckLayerAvailability",
        "ecr:PutImage",
        "ecr:InitiateLayerUpload",
        "ecr:UploadLayerPart",
        "ecr:CompleteLayerUpload",
        "ecr:SetRepositoryPolicy",
        "ecr:GetRepositoryPolicy",
        "ecr:DeleteRepository",
        "ecr:TagResource",
        "ecr:UntagResource",
        "ecr:ListTagsForResource"
      ],
      "Resource": "*"
    },
    {
      "Sid": "S3",
      "Effect": "Allow",
      "Action": [
        "s3:CreateBucket",
        "s3:GetBucketLocation",
        "s3:PutObject",
        "s3:GetObject",
        "s3:ListBucket",
        "s3:DeleteObject",
        "s3:GetBucketVersioning",
        "s3:PutBucketVersioning",
        "s3:TagResource",
        "s3:GetBucketTagging",
        "s3:PutBucketTagging",
        "s3:PutEncryptionConfiguration",
        "s3:GetEncryptionConfiguration",
        "s3:PutBucketPublicAccessBlock",
        "s3:GetBucketPublicAccessBlock",
        "s3:PutBucketPolicy",
        "s3:GetBucketPolicy"
      ],
      "Resource": "*"
    },
    {
      "Sid": "Events",
      "Effect": "Allow",
      "Action": [
        "events:DescribeRule",
        "events:PutRule",
        "events:DeleteRule",
        "events:PutTargets",
        "events:RemoveTargets",
        "events:ListTargetsByRule"
      ],
      "Resource": "*"
    }
  ]
}
EOF
)

# ポリシーが既に存在するかチェック
if aws iam get-policy \
  --policy-arn "arn:aws:iam::${ACCOUNT_ID}:policy/${POLICY_NAME}" \
  ${AWS_PROFILE_OPT} >/dev/null 2>&1; then
  echo "Policy ${POLICY_NAME} already exists. Updating..."
  POLICY_ARN="arn:aws:iam::${ACCOUNT_ID}:policy/${POLICY_NAME}"
  
  # 新しいバージョンを作成
  POLICY_VERSION=$(aws iam create-policy-version \
    --policy-arn "${POLICY_ARN}" \
    --policy-document "${POLICY_DOCUMENT}" \
    --set-as-default \
    ${AWS_PROFILE_OPT} \
    --query PolicyVersion.VersionId --output text)
  
  echo "Policy version ${POLICY_VERSION} created and set as default."
else
  echo "Creating new policy..."
  POLICY_ARN=$(aws iam create-policy \
    --policy-name "${POLICY_NAME}" \
    --policy-document "${POLICY_DOCUMENT}" \
    ${AWS_PROFILE_OPT} \
    --query Policy.Arn --output text)
  
  echo "Policy created: ${POLICY_ARN}"
fi

############################################
# 2. IAM ユーザー作成
############################################

echo ""
echo "Checking if IAM user exists: ${USER_NAME}"

if aws iam get-user \
  --user-name "${USER_NAME}" \
  ${AWS_PROFILE_OPT} >/dev/null 2>&1; then
  echo "User ${USER_NAME} already exists."
else
  echo "Creating IAM user: ${USER_NAME}"
  aws iam create-user \
    --user-name "${USER_NAME}" \
    ${AWS_PROFILE_OPT} >/dev/null
  echo "User created: ${USER_NAME}"
fi

############################################
# 3. ポリシーをユーザーにアタッチ
############################################

echo ""
echo "Attaching policy to user..."

# 既にアタッチされているかチェック
if aws iam list-attached-user-policies \
  --user-name "${USER_NAME}" \
  ${AWS_PROFILE_OPT} \
  --query "AttachedPolicies[?PolicyArn=='${POLICY_ARN}'].PolicyArn" \
  --output text | grep -q "${POLICY_ARN}"; then
  echo "Policy already attached to user."
else
  aws iam attach-user-policy \
    --user-name "${USER_NAME}" \
    --policy-arn "${POLICY_ARN}" \
    ${AWS_PROFILE_OPT} >/dev/null
  echo "Policy attached to user."
fi

############################################
# 4. アクセスキー作成（オプション）
############################################

if [[ "${CREATE_ACCESS_KEY}" == "true" ]]; then
  echo ""
  echo "Creating access key for user..."
  
  # 既存のアクセスキーをチェック
  EXISTING_KEYS=$(aws iam list-access-keys \
    --user-name "${USER_NAME}" \
    ${AWS_PROFILE_OPT} \
    --query 'AccessKeyMetadata[].AccessKeyId' \
    --output text)
  
  if [[ -n "${EXISTING_KEYS}" ]]; then
    echo "WARNING: User already has access keys:"
    echo "${EXISTING_KEYS}" | tr '\t' '\n' | while read -r key_id; do
      echo "  - ${key_id}"
    done
    echo ""
    read -p "Create new access key anyway? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
      echo "Skipping access key creation."
      CREATE_ACCESS_KEY="false"
    fi
  fi
  
  if [[ "${CREATE_ACCESS_KEY}" == "true" ]]; then
    ACCESS_KEY_OUTPUT=$(aws iam create-access-key \
      --user-name "${USER_NAME}" \
      ${AWS_PROFILE_OPT} \
      --output json)
    
    ACCESS_KEY_ID=$(echo "${ACCESS_KEY_OUTPUT}" | jq -r '.AccessKey.AccessKeyId')
    SECRET_ACCESS_KEY=$(echo "${ACCESS_KEY_OUTPUT}" | jq -r '.AccessKey.SecretAccessKey')
    
    echo ""
    echo "=========================================="
    echo "Access Key Created Successfully!"
    echo "=========================================="
    echo ""
    echo "Access Key ID: ${ACCESS_KEY_ID}"
    echo "Secret Access Key: ${SECRET_ACCESS_KEY}"
    echo ""
    echo "⚠️  IMPORTANT: Save these credentials securely!"
    echo "   The secret access key will only be shown once."
    echo ""
    echo "To use these credentials, run:"
    echo ""
    echo "  export AWS_ACCESS_KEY_ID=${ACCESS_KEY_ID}"
    echo "  export AWS_SECRET_ACCESS_KEY=${SECRET_ACCESS_KEY}"
    echo "  export AWS_DEFAULT_REGION=ap-northeast-1"
    echo ""
    echo "Then you can run:"
    echo "  sam deploy --guided"
    echo ""
  fi
else
  echo ""
  echo "Skipping access key creation (CREATE_ACCESS_KEY=false)."
  echo "To create access keys later, run:"
  echo "  aws iam create-access-key --user-name ${USER_NAME}"
fi

############################################
# 5. 完了メッセージ
############################################

echo ""
echo "=========================================="
echo "Setup Complete!"
echo "=========================================="
echo ""
echo "IAM User: ${USER_NAME}"
echo "Policy ARN: ${POLICY_ARN}"
echo ""
echo "This user has all necessary permissions to run 'sam deploy'."
echo ""

