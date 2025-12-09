## Lambda Web Adapter + Node.js (Express) サンプル

このプロジェクトは、AWS の記事「Lambda Web Adapter でウェブアプリを (ほぼ) そのままサーバーレス化する」([builders.flash](https://aws.amazon.com/jp/builders-flash/202301/lambda-web-adapter/)) の内容に沿って、Node.js (Express) アプリを Lambda Web Adapter 経由で AWS Lambda にデプロイする最小構成のサンプルです。

### 構成ファイル

- `server.mjs` : シンプルな Express サーバー。`/` と `/healthz` を提供。
- `package.json` : Node.js の依存関係定義。
- `Dockerfile` : Lambda Web Adapter を組み込んだコンテナイメージ定義。
- `template.yaml` : SAM/CloudFormation テンプレート。Lambda 関数、Lambda 実行ロール、デプロイ用 IAM ユーザー/ポリシーを定義（ECR リポジトリは SAM が自動管理）。
- `create-deploy-user.sh` : SAM デプロイ用 IAM ユーザーとポリシーを自動作成するスクリプト。
- `cleanup-failed-stack.sh` : 失敗した CloudFormation スタックを削除するスクリプト。
- `deploy.sh` : 手動デプロイ用スクリプト（SAM を使わずに ECR/Lambda を直接操作したい場合に使用）。

### 事前準備

以下のツールがインストールされ、設定されている必要があります。

#### 1. AWS CLI v2

**インストール確認:**

```bash
aws --version
# aws-cli/2.x.x のように表示されれば OK
```

**未インストールの場合:**

- macOS: `brew install awscli`
- その他: [公式ドキュメント](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) を参照

**設定:**

```bash
aws configure
# AWS Access Key ID: あなたのアクセスキー
# AWS Secret Access Key: あなたのシークレットキー
# Default region name: ap-northeast-1 など
# Default output format: json など
```

**認証確認:**

```bash
aws sts get-caller-identity
# Account, UserId, Arn が表示されれば OK
```

#### 2. AWS SAM CLI

**インストール確認:**

```bash
sam --version
# SAM CLI, version x.x.x のように表示されれば OK
```

**未インストールの場合:**

- macOS: `brew install aws-sam-cli`
- その他: [公式ドキュメント](https://docs.aws.amazon.com/serverless-application-model/latest/developerguide/install-sam-cli.html) を参照

#### 3. Docker

**インストール確認:**

```bash
docker --version
# Docker version x.x.x のように表示されれば OK
```

**未インストールの場合:**

- macOS: [Docker Desktop for Mac](https://www.docker.com/products/docker-desktop/) をインストール
- その他: [公式ドキュメント](https://docs.docker.com/get-docker/) を参照

**動作確認:**

```bash
docker ps
# エラーが出なければ OK（Docker Desktop が起動している必要があります）
```

#### 4. AWS アカウント & 必要な権限

**`sam build` に必要な権限:**

- **不要です**（ローカルで Docker を使ってビルドするだけなので、AWS へのアクセスは不要）

**`sam deploy` に必要な権限:**

`sam deploy` は CloudFormation スタックを作成/更新するため、以下の権限が必要です。

**必須の権限:**

1. **CloudFormation の操作権限**

   - `cloudformation:CreateStack`
   - `cloudformation:UpdateStack`
   - `cloudformation:DeleteStack`
   - `cloudformation:DescribeStacks`
   - `cloudformation:DescribeStackEvents`
   - `cloudformation:DescribeStackResources`
   - `cloudformation:GetTemplate`
   - `cloudformation:ValidateTemplate`
   - `cloudformation:CreateChangeSet`
   - `cloudformation:DescribeChangeSet`
   - `cloudformation:ExecuteChangeSet`
   - `cloudformation:DeleteChangeSet`
   - `cloudformation:ListStackResources`

2. **IAM の操作権限**（ロール/ポリシー/ユーザー作成のため）

   - `iam:CreateRole`
   - `iam:DeleteRole`
   - `iam:GetRole`
   - `iam:PassRole`
   - `iam:AttachRolePolicy`
   - `iam:DetachRolePolicy`
   - `iam:PutRolePolicy`
   - `iam:DeleteRolePolicy`
   - `iam:GetRolePolicy`
   - `iam:CreateUser`
   - `iam:DeleteUser`
   - `iam:GetUser`
   - `iam:PutUserPolicy`
   - `iam:DeleteUserPolicy`
   - `iam:GetUserPolicy`
   - `iam:ListAttachedRolePolicies`
   - `iam:ListRolePolicies`
   - `iam:ListUserPolicies`

3. **Lambda の操作権限**

   - `lambda:CreateFunction`
   - `lambda:UpdateFunctionCode`
   - `lambda:UpdateFunctionConfiguration`
   - `lambda:GetFunction`
   - `lambda:DeleteFunction`
   - `lambda:CreateFunctionUrlConfig`
   - `lambda:GetFunctionUrlConfig`
   - `lambda:DeleteFunctionUrlConfig`
   - `lambda:AddPermission`
   - `lambda:RemovePermission`
   - `lambda:GetPolicy`

4. **ECR の操作権限**（リポジトリ作成 & イメージ push のため）

   - `ecr:CreateRepository`
   - `ecr:DescribeRepositories`
   - `ecr:GetAuthorizationToken`
   - `ecr:BatchCheckLayerAvailability`
   - `ecr:PutImage`
   - `ecr:InitiateLayerUpload`
   - `ecr:UploadLayerPart`
   - `ecr:CompleteLayerUpload`
   - `ecr:SetRepositoryPolicy`
   - `ecr:GetRepositoryPolicy`
   - `ecr:DeleteRepository`

5. **S3 の操作権限**（SAM がアーティファクトを一時保存するため）
   - `s3:CreateBucket`
   - `s3:GetBucketLocation`
   - `s3:PutObject`
   - `s3:GetObject`
   - `s3:ListBucket`
   - `s3:DeleteObject`
   - `s3:GetBucketVersioning`
   - `s3:PutBucketVersioning`

**簡単な方法:**

- **管理者権限（`AdministratorAccess`）** があれば上記すべてをカバーします
- 開発・検証環境では管理者権限を使うのが最も簡単です

**最小権限で運用する場合:**
上記の権限を個別に設定するか、以下のようなカスタムポリシーを作成してアタッチしてください:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "cloudformation:*",
        "iam:*",
        "lambda:*",
        "ecr:*",
        "s3:CreateBucket",
        "s3:GetBucketLocation",
        "s3:PutObject",
        "s3:GetObject",
        "s3:ListBucket",
        "s3:DeleteObject",
        "s3:GetBucketVersioning",
        "s3:PutBucketVersioning"
      ],
      "Resource": "*"
    }
  ]
}
```

**注意:** 本番環境では、`Resource: "*"` ではなく、必要最小限のリソースに絞ることを推奨します。

### SAM デプロイ用 IAM ユーザー作成（推奨）

`sam deploy` を実行するための専用 IAM ユーザーとポリシーを自動で作成するスクリプトを用意しています。

**実行方法:**

```bash
cd /Users/satotaku/Downloads/test_deploy

# 管理者権限を持つ IAM ユーザー/ロールで実行してください
./create-deploy-user.sh
```

**オプション（環境変数でカスタマイズ可能）:**

```bash
# ユーザー名を変更（デフォルト: sam-deploy-user）
export USER_NAME=my-sam-deploy-user

# ポリシー名を変更（デフォルト: sam-deploy-policy）
export POLICY_NAME=my-sam-deploy-policy

# アクセスキーを作成しない（デフォルト: true）
export CREATE_ACCESS_KEY=false

./create-deploy-user.sh
```

**スクリプトの動作:**

1. IAM ポリシーを作成（既存の場合は更新）
2. IAM ユーザーを作成（既存の場合はスキップ）
3. ポリシーをユーザーにアタッチ
4. アクセスキーを作成（オプション、デフォルトで作成）

**作成されたアクセスキーの使い方:**

スクリプト実行時に表示されるアクセスキー ID とシークレットアクセスキーを使って、以下のように設定します:

```bash
export AWS_ACCESS_KEY_ID=AKIA...
export AWS_SECRET_ACCESS_KEY=...
export AWS_DEFAULT_REGION=ap-northeast-1

# これで sam deploy が実行できます
sam deploy --guided
```

**注意:** アクセスキーのシークレットは一度しか表示されません。必ず安全な場所に保存してください。

### SAM でのデプロイ手順（推奨）

```bash
cd /Users/satotaku/Downloads/test_deploy

# 1. ビルド（Dockerfile を使ってコンテナイメージをビルド）
sam build

# 2. デプロイ（初回は対話式で実行してプロンプトに従う）
sam deploy --guided
```

`sam deploy --guided` 実行時に、スタック名・リージョン・ECR リポジトリなどを対話的に設定できます。  
デプロイ完了後、CloudFormation の出力として Lambda Function URL やデプロイ用 IAM ユーザー名などが確認できます。

### トラブルシューティング

#### デプロイが失敗した場合（ROLLBACK_FAILED など）

デプロイが失敗してスタックが `ROLLBACK_FAILED` や `ROLLBACK_COMPLETE` 状態になった場合、以下の手順でクリーンアップしてから再デプロイしてください:

```bash
# 1. 失敗したスタックを削除
./cleanup-failed-stack.sh

# または手動で削除する場合
aws cloudformation delete-stack --stack-name sam-app --region ap-northeast-1

# 2. 削除が完了するまで待つ（数分かかる場合があります）
aws cloudformation wait stack-delete-complete --stack-name sam-app --region ap-northeast-1

# 3. 再度ビルド & デプロイ
sam build
sam deploy --guided
```

#### エラーの詳細を確認する場合

CloudFormation コンソールでスタックのイベントを確認するか、以下のコマンドでエラーを確認できます:

```bash
aws cloudformation describe-stack-events \
  --stack-name sam-app \
  --region ap-northeast-1 \
  --query 'StackEvents[?ResourceStatus==`CREATE_FAILED` || ResourceStatus==`ROLLBACK_FAILED`]' \
  --output table
```
