# ISSUE-1644 プレビューで対象を替える前に元の固定値の数式を確定する

- 対象 [#1644](https://github.com/ButaMonky/vahren-extension/issues/1644)、[担当・限定承認](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7797321548)。Dot 5番、起点 `98ef2ba5d4103b4882d60e4f13539a2a215dade2`、枝 `dot/1644-preview-commit-formula`。
- 元と症状: 拡大率100%のAに `5^3` を入力し、プレビューでBを選択すると合成入力でも元Aの式が失われる。タイムライン上でBを選ぶと元Aが125%になる。ウィンドウのフォーカスを外れた時点で式は125へ整形されているが、値が処理される前に設定の対象がBへ替わる。
- 修正範囲: 設定の通常固定値の直接入力が焦点を失う入口 `cutscene_track_bar.gd::_end_edit` のみ。元の欄で解釈した式を対象変更より前に確定する。共通スピンボックス、Editor/Guide、保存、式の文法、移動時区間端点、ドラッグ・描画、WAVは変更しない。#2336は同ファイルの固定Xドラッグ表示の別箇所で、今回先行。その枝や作業場所は変えない。
- 合格: Godot 4.7.2／Dummy／1920×1080、1366×768で、Aの有効式を1回だけ通知・保存し、Bの75%は保つ。通常/Altのプレビュー切替、Enter、Tab、Escape、無効式、タイムライン切替、他の操作とUndo/Redoを旧新同じ試験で比較。直接の内部選択で古いIDの編集が新しい帯へ移らない。物理およびAviUtl2実機は別に確認する。保存と式の既存正式試験を壊さず、独立査読と最新CIを通す。

```scope
allow: docs/codex/tasks/ISSUE-1644-preview-commit-formula.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_track_bar.gd
allow: prototypes/09_strategy/tests/editor_issue_1644_preview_commit_formula.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1644-preview-commit-formula.md
```
