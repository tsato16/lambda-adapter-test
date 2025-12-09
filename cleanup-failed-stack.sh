#!/usr/bin/env bash
set -euo pipefail

# 失敗した CloudFormation スタックを削除するスクリプト

STACK_NAME="${STACK_NAME:-sam-app}"
AWS_REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-ap-northeast-1}}"
AWS_PROFILE_OPT="${AWS_PROFILE:+--profile ${AWS_PROFILE}}"

echo "Deleting failed stack: ${STACK_NAME} in region ${AWS_REGION}"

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

# ROLLBACK_FAILED 状態のスタックは強制削除が必要な場合がある
if [[ "${STACK_STATUS}" == "ROLLBACK_FAILED" ]] || [[ "${STACK_STATUS}" == "ROLLBACK_COMPLETE" ]]; then
  echo "Stack is in ${STACK_STATUS} state. Attempting to delete..."
  
  # まず通常の削除を試みる
  if aws cloudformation delete-stack \
    --stack-name "${STACK_NAME}" \
    --region "${AWS_REGION}" \
    ${AWS_PROFILE_OPT} 2>/dev/null; then
    echo "Delete stack command sent. Waiting for deletion to complete..."
    aws cloudformation wait stack-delete-complete \
      --stack-name "${STACK_NAME}" \
      --region "${AWS_REGION}" \
      ${AWS_PROFILE_OPT} || true
  else
    echo "ERROR: Failed to delete stack. You may need to delete it manually from the AWS Console."
    echo "Or try: aws cloudformation delete-stack --stack-name ${STACK_NAME} --region ${AWS_REGION}"
    exit 1
  fi
else
  echo "Stack is in ${STACK_STATUS} state. Deleting..."
  aws cloudformation delete-stack \
    --stack-name "${STACK_NAME}" \
    --region "${AWS_REGION}" \
    ${AWS_PROFILE_OPT}
  
  echo "Delete stack command sent. Waiting for deletion to complete..."
  aws cloudformation wait stack-delete-complete \
    --stack-name "${STACK_NAME}" \
    --region "${AWS_REGION}" \
    ${AWS_PROFILE_OPT} || true
fi

echo "Stack deletion completed."

