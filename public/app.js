// API呼び出し回数をカウント（ローカルストレージに保存）
let requestCount = parseInt(localStorage.getItem('requestCount') || '0');

// DOM要素の取得
const actionButton = document.getElementById('actionButton');
const resultContainer = document.getElementById('result');
const statusContainer = document.getElementById('status');

// ボタンクリックイベント
actionButton.addEventListener('click', async () => {
    // ボタンを無効化
    actionButton.disabled = true;
    actionButton.textContent = '実行中...';
    
    // ステータスをクリア
    clearStatus();
    showStatus('APIを呼び出しています...', 'info');
    
    try {
        // API呼び出し
        const response = await fetch('/api/action', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
            },
            body: JSON.stringify({
                timestamp: new Date().toISOString(),
            }),
        });
        
        if (!response.ok) {
            throw new Error(`HTTP error! status: ${response.status}`);
        }
        
        const data = await response.json();
        
        // リクエスト回数をインクリメント
        requestCount++;
        localStorage.setItem('requestCount', requestCount.toString());
        
        // 結果を表示
        displayResult(data);
        showStatus('✅ API呼び出しが成功しました！', 'success');
        
    } catch (error) {
        console.error('Error:', error);
        showStatus(`❌ エラーが発生しました: ${error.message}`, 'error');
        resultContainer.classList.remove('show');
    } finally {
        // ボタンを再有効化
        actionButton.disabled = false;
        actionButton.textContent = 'アクション実行';
    }
});

// 結果を表示する関数
function displayResult(data) {
    resultContainer.innerHTML = `
        <h3>実行結果</h3>
        <div class="result-item">
            <strong>現在時刻</strong>
            <span>${data.timestamp}</span>
        </div>
        <div class="result-item">
            <strong>サーバー時刻</strong>
            <span>${data.serverTime}</span>
        </div>
        <div class="result-item">
            <strong>リクエスト回数（このセッション）</strong>
            <span>${requestCount}回</span>
        </div>
        <div class="result-item">
            <strong>サーバー側のリクエストID</strong>
            <span>${data.requestId || 'N/A'}</span>
        </div>
        <div class="result-item">
            <strong>メッセージ</strong>
            <span>${data.message}</span>
        </div>
    `;
    resultContainer.classList.add('show');
}

// ステータスメッセージを表示する関数
function showStatus(message, type) {
    statusContainer.textContent = message;
    statusContainer.className = `status-container ${type}`;
}

// ステータスをクリアする関数
function clearStatus() {
    statusContainer.textContent = '';
    statusContainer.className = 'status-container';
}

// ページ読み込み時にリクエスト回数を表示
window.addEventListener('DOMContentLoaded', () => {
    if (requestCount > 0) {
        showStatus(`このセッションで ${requestCount} 回のリクエストを送信しました`, 'info');
    }
});

