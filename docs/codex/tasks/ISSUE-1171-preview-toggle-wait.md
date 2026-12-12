# ISSUE-1171 カットシーン下見の表示・音を切り替えても待ちの経過を保つ
Codex、起点4d93063d、枝 codex/1171-preview-toggle-wait。親 #1563。#1567（3f345956）の待ちに関する変更と試験を引き継ぐ。
下見中に帯の表示・消音・単独試聴・全解除を変更しても、再生位置や待ち経過と独立して動く部品の時刻を保つ。残りの時間で進む。明示シークと通常再生は変えない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1171_preview_toggle_wait.gd
allow: prototypes/09_strategy/tests/editor_issue_1171_preview_toggle_wait.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1171-preview-toggle-wait.md
```
