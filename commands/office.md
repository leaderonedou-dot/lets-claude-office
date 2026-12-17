---
description: 打開 Let's Claude Office 辦公室畫面（在瀏覽器顯示所有執行中的 session）
allowed-tools: Bash(bash:*)
---

!`bash "${CLAUDE_PLUGIN_ROOT}/scripts/open-office.sh"`

上面是開啟辦公室頁面的結果。請用一句繁體中文告訴使用者：辦公室已在瀏覽器打開，以及檔案位置。
如果上面顯示失敗，請改用 Bash 執行 `bash "${CLAUDE_PLUGIN_ROOT}/scripts/open-office.sh"`；仍失敗就告訴使用者手動打開 `~/.claude/lets-office/index.html`。
