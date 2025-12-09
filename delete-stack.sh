#!/usr/bin/env bash
set -euo pipefail

############################################
# CloudFormation スタック削除スクリプト
############################################

# 設定値（環境変数があれば優先し、なければデフォルト）
STACK_NAME="${STACK_NAME:-sam-app}"
AWS_REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-ap-northeast-1}}"
AWS_PROFILE_OPT="${AWS_PROFILE:+--profile ${AWS_PROFILE}}"

echo "Deleting CloudFormation stack: ${STACK_NAME} in region ${AWS_REGION}"

# スタックの状態を確認
STACK_STATUS=$(aws cloudformation describe-stacks \
  --stack-name "${STACK_NAME}" \
  --region "${AWS_REGION}" \
  ${AWS_PROFILE_OPT} \
  --query 'Stacks[0].StackStatus' \
  --output text 2>/dev/null || echo "NOT_FOUND")

if [[ "${STACK_STATUS}" == "NOT_FOUND" ]]; then
  echo "Stack ${STACK_NAME} does not exist. Nothing to delete."
  exit 0
fi

echo "Current stack status: ${STACK_STATUS}"

# ROLLBACK_FAILED や DELETE_FAILED 状態のスタックは強制削除が必要な場合がある
if [[ "${STACK_STATUS}" == "ROLLBACK_FAILED" ]] || [[ "${STACK_STATUS}" == "DELETE_FAILED" ]]; then
  echo ""
  echo "WARNING: Stack is in ${STACK_STATUS} state."
  echo "You may need to manually delete resources that failed to delete."
  echo ""
  echo "Checking for failed delete events..."
  
  FAILED_DELETES=$(aws cloudformation describe-stack-events \
    --stack-name "${STACK_NAME}" \
    --region "${AWS_REGION}" \
    ${AWS_PROFILE_OPT} \
    --query 'StackEvents[?ResourceStatus==`DELETE_FAILED`].[LogicalResourceId,ResourceType,ResourceStatusReason]' \
    --output table 2>/dev/null || echo "")
  
  if [[ -n "${FAILED_DELETES}" ]]; then
    echo "${FAILED_DELETES}"
    echo ""
    echo "Please manually delete the above resources from AWS Console or CLI,"
    echo "then run this script again."
    exit 1
  fi
fi

# スタック削除
echo ""
echo "Deleting stack..."
if aws cloudformation delete-stack \
  --stack-name "${STACK_NAME}" \
  --region "${AWS_REGION}" \
  ${AWS_PROFILE_OPT} 2>/dev/null; then
  echo "Delete stack command sent. Waiting for deletion to complete..."
  
  # 削除完了を待機（タイムアウトは30分）
  if aws cloudformation wait stack-delete-complete \
    --stack-name "${STACK_NAME}" \
    --region "${AWS_REGION}" \
    ${AWS_PROFILE_OPT} 2>/dev/null; then
    echo ""
    echo "✅ Stack ${STACK_NAME} has been successfully deleted."
  else
    echo ""
    echo "⚠️  Stack deletion is in progress or timed out."
    echo "Check the status with:"
    echo "  aws cloudformation describe-stacks --stack-name ${STACK_NAME} --region ${AWS_REGION}"
    exit 1
  fi
else
  echo "ERROR: Failed to delete stack. You may need to delete it manually from the AWS Console."
  exit 1
fi

