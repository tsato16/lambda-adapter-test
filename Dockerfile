FROM node:22

# Lambda Web Adapter をインストール（記事の記載どおり）
COPY --from=public.ecr.aws/awsguru/aws-lambda-adapter:0.9.0 /lambda-adapter /opt/extensions/lambda-adapter

WORKDIR /usr/src/app

COPY package.json ./
RUN npm install --omit=dev

COPY server.mjs ./
COPY public ./public

# Lambda Web Adapter がバックエンドアプリに接続するポート
ENV PORT=3000

# デフォルト CMD は通常の Node.js アプリの起動
CMD ["npm", "start"]


