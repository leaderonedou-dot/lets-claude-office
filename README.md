# Let's Claude Office 🏢🐈

![Let's Claude Office 全景](docs/overview.png)

一間開在城市高樓裡的像素風 3D 辦公室，窗外的天空和大樓會跟著你當地的時間從清晨、白天、黃昏變到夜晚。你每開一個 Claude Code session，就有一位 Q 版主管上班：
工作中會快步走回自己的辦公室，等你回覆時會停下來、名牌閃黃字，閒置時就在辦公室裡到處逛。

- 七位主管穿著彩虹七色的衣服，各自管一間部門，名牌上直接寫職稱：總經理、營運總監、財務經理、技術總監、採購經理、行銷經理、人資經理
- 中間是動物森友會風的公共廣場：草地、石板步道、圍著噴水池的圓形廣場，還有圓圓的樹、鬱金香花圃、路燈、長椅和布告欄
- 技術部有八格監控牆、三螢幕值班桌、機房機櫃和桌上的系統拓撲投影；行銷部有社群動態牆、直播環形燈和一直往上冒的按讚反應
![技術部](docs/cto.png)

- 用 Three.js 做在單一 HTML 檔裡，沒有建置步驟

## 安裝

```text
/plugin marketplace add leaderonedou-dot/lets-claude-office
/plugin install lets-claude-office@lets-claude-office
```

如果第一行出現 SSH 或 `Permission denied (publickey)` 錯誤，表示這台電腦沒有設定 GitHub 的 SSH 金鑰，改用完整網址：

```text
/plugin marketplace add https://github.com/leaderonedou-dot/lets-claude-office.git
```

重新啟動 Claude Code，然後輸入：

```text
/office
```

瀏覽器會打開 `~/.claude/lets-office/index.html`。

## 運作方式

```
Claude Code hooks ──► scripts/office-hook.sh ──► ~/.claude/lets-office/roster.js ◄── index.html 每 2 秒讀一次
```

| Hook 事件 | 狀態 |
|---|---|
| `SessionStart` | 閒置（分配座位） |
| `UserPromptSubmit` | 工作中 |
| `PreToolUse` | 工作中；如果工具是 `AskUserQuestion` 則改成 **等你回覆** |
| `PostToolUse` | 工作中（任何工具跑完都回到工作中） |
| `PermissionRequest` | **等你回覆**（記下要允許的工具名稱） |
| `Notification` | 只有真的要你處理（`permission_prompt`、`elicitation_dialog`）才算 **等你回覆**；閒置提醒不算 |
| `Stop` | 閒置 |
| `SessionEnd` | 離開座位 |

- **座位**：第 N 個開的 session 坐第 N 位主管（會補最小的空位）。超過七個會列成「訪客」。
- **指派**：在畫面左上角的設定裡，每位主管有一欄「負責資料夾」，填專案資料夾名稱，多個用逗號分開，例如技術總監填 `ml-pipeline, api-server`。在那些資料夾開的 session 會坐到這位主管的位子。沒指派到的 session 照開啟順序坐其他空位，會先避開有指派的位子。指派表只存在瀏覽器裡，不會寫進任何檔案。
- **跳去回覆**：有主管在等你回覆時，畫面上方會跳出提示，寫出要你處理什麼（例如「要你允許：執行終端機指令（Bash）」、「有問題要你回答」、「計畫等你核准」），按「去回覆 →」就會打開 Claude 桌面 app，直接跳到那個 session。主管的資訊卡上也有同樣的按鈕（沒在等的時候是「打開 session」）。在終端機開的 session 沒辦法從網頁跳過去，提示會請你切回終端機。
- **清理**：每次 hook 執行時，已結束的 Claude process 會自動移除。
- **速度**：腳本是純 bash，有 `jq` 就用，沒有也能跑，每次約 40ms。

### 隱私

`roster.js` 只存這幾個欄位：**session id（加上桌面 app 自己的 session id，`local_` 開頭，用來跳回那個 session）、專案資料夾名稱（cwd 的最後一段）、狀態、process id、時間**；在等你回覆時，另外記下要你處理的種類和工具的**名稱**（例如 `perm:Bash`、`question`、`plan`），不記指令、檔案、問題內容或任何工具輸入。
hook 收到的內容（可能包含你的 prompt 或工具輸入）只在記憶體裡讀出上面那些欄位，**絕對不會寫進任何檔案**。
腳本不會在 stdout 印任何東西，所以也不會被加進 Claude 的對話裡。

## 操作

| 按鍵 | 動作 |
|---|---|
| `1`–`7` | 飛到對應房間 |
| `0` / `Home` | 回全景 |
| `←` `→` | 切換房間 |
| `Esc` | 關閉資訊卡 |
| 滑鼠拖曳 / 滾輪 | 旋轉 / 縮放 |

- 點房間或人物，鏡頭會飛過去，旁邊跳出資訊卡。
- 左上角齒輪是設定：可以改公司名稱、房間名稱、職稱、負責資料夾，還有像素顆粒大小。設定只存在瀏覽器的 localStorage。
- 支援手機寬度；系統開啟「減少動態效果」時會跳過開場動畫、鏡頭不飛行、霓虹燈不閃。

網址參數：`?demo`（示範模式）、`?nointro`（跳過開場）、`?view=room:3` / `?view=exec:0` / `?view=settings`（直接進入某個畫面）、`?hour=18`（指定時間，看黃昏或夜景）。
直接打開 `office/index.html`、旁邊又沒有 `roster.js` 時，會自動進入示範模式。

## 檔案結構

```
.claude-plugin/plugin.json       plugin 資訊
.claude-plugin/marketplace.json  讓 repo 本身就是一個 marketplace
hooks/hooks.json                 七個 command hooks
scripts/office-hook.sh           寫 roster.js 的 bash 腳本
scripts/open-office.sh           /office 用來安裝並打開頁面
commands/office.md               /office 指令
office/index.html                辦公室頁面（Three.js，單一檔案）
```

頁面會從 jsDelivr 載入 Three.js 0.170 和 [俐方體 11 號（Cubic 11）](https://github.com/ACh-K/Cubic-11) 像素字體，第一次打開需要網路。

## 授權

MIT
