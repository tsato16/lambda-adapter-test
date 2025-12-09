import express from "express";
import path from "path";
import { fileURLToPath } from "url";

const app = express();
const port = process.env.PORT || 3000;

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

// JSON ボディパーサー
app.use(express.json());

// 静的ファイル配信（CSS, JS, 画像など）
app.use(express.static(path.join(__dirname, "public")));

// ルートパスは index.html を返す（SPA対応）
app.get("/", (_req, res) => {
  res.sendFile(path.join(__dirname, "public", "index.html"));
});

// Lambda Web Adapter のヘルスチェック用に利用できるパス
app.get("/healthz", (_req, res) => {
  res.status(200).send("ok");
});

// API エンドポイント: ボタンクリック時に呼び出される
app.post("/api/action", (req, res) => {
  const clientTimestamp = req.body.timestamp || new Date().toISOString();
  const serverTime = new Date().toISOString();
  const requestId =
    req.headers["x-amzn-requestid"] ||
    req.headers["x-request-id"] ||
    `req-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;

  // 簡単な処理の例: 時刻の差分を計算
  const clientDate = new Date(clientTimestamp);
  const serverDate = new Date(serverTime);
  const timeDiff = Math.abs(serverDate - clientDate);

  res.json({
    message: "アクションが正常に実行されました！",
    timestamp: clientTimestamp,
    serverTime: serverTime,
    requestId: requestId,
    timeDifference: `${timeDiff}ms`,
    environment: process.env.AWS_LAMBDA_FUNCTION_NAME ? "Lambda" : "Local",
  });
});

app.listen(port, () => {
  // Lambda 実行環境では基本的にログは CloudWatch Logs に送られる
  console.log(`App listening on port ${port}`);
});
