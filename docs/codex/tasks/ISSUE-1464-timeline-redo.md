# ISSUE-1464 設定欄を開くだけで演出の履歴を失う不具合

- 担当 Codex。起点 `7828315df8560d7980104c5a0468cee43fc3225e`、枝 `codex/1464-cutscene-history-read-only`。先行 #1465。関連 #1160・#1158。
- テキスト、メッセージ窓、選択肢の設定表示だけでは省略された設定を書き足さない。値を編集したときは従来の保存・履歴に従う。
- 設定を省略した帯を100段から101段へドラッグし、取り消しとやり直しを照合する。再構築した設定欄は既定値を表示する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_cutscene_timeline_pointer.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1464-timeline-redo.md
```
