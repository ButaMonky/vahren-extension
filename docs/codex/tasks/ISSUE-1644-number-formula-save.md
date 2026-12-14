# #1644 数式入力中の保存も Enter と同じ値にする

作者の個別承認（2026-12-15、#228 コメント7706688242）。保護文書の例外は本書の新規追加1枚だけ。起点 `97b7a582`、枝 `dot/1644-number-formula-save`。#2083 のドラッグ処理には触れない。

戦略地図から通常保存・別名保存する直前、入力中のカットシーン用数値欄だけ既存の式確定処理に通してから従来の確定を1回行う。式の解釈は #1935、尺と一般数値欄は #1271・#1289 を維持。修復用下書きの入口、保存形式、共通部品、画面構成は変更しない。

拡大率100%に `5^3` を入力し、Enter前の Ctrl+S／Ctrl+Shift+S で125%を厳格再読込。別帯75%を維持。別名の取消は原本不変・新規出力なし・編集と未保存印を残し、Undo 1回で復帰。Enter・数値・無効式・Esc も対照。専用試験の修正前後、既存回帰試験、範囲検査（全体禁止は本書1枚のみ、4パス個別照合）、独立レビューを記録。

```scope
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1644_number_formula_save.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1644-number-formula-save.md
```
