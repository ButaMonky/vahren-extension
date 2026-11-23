# Codex との共同作業

Claude（Anthropic）と Codex（OpenAI）が同じフォルダ（`Documents\迫真戦記\vahren-extension`）で作業するためのきまり。

## 流れ
1. Claude が仕様書を書く：`docs/codex/tasks/TASK-番号_名前.md`
2. ユーザーが Codex に頼む（下の「頼み方」）
3. Codex は仕様書のブランチで作業し、コミットし、報告書を書く：`docs/codex/reports/日付_TASK-番号.md`
4. ユーザーが Claude に「Codex が終わった」と伝える
5. Claude が報告書と変更（`git diff 元のブランチ..Codex のブランチ`）を読み、試験を回して確認し、結果をユーザーに伝える
6. ユーザーが良しとしたら、まとめる（merge）・GitHub へ送る（push）

## 頼み方（Codex への最初の一言の例）
```
AGENTS.md と CLAUDE.md を読んでから、docs/codex/tasks/TASK-001_map-editor.md の仕様どおりに作業してください。
作業が終わったら、AGENTS.md の 5 章に従って報告書を書いてコミットしてください。push はしないでください。
```

## ぶつからないために
- Codex が作業している間、Claude は Codex の仕様書に書いたファイル（今は `prototypes/09_strategy/scripts/editor/`）を変えない。
- 同じ時に作業するときは、ブランチを分ける（Codex は `codex/...`、Claude は別のブランチ）。

## 一覧
| 番号 | 内容 | 状態 |
|---|---|---|
| TASK-001 | マップエディターの編集機能（範囲のコピー・貼り付け・回転、図形で塗る、地図の大きさ、表示、バックアップ） | 依頼前 |
