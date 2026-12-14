# #1644 テキストの表示設定を実機の並びに合わせる

第1段階。wave1226 e5e23427。実機「文字設定126」および提供画像と同梱説明書の項目を参照。右欄のサイズ・字間・行間、フォント選択、通常時の独自の音量欄を補助表示へ。既存の入力・履歴・プレビュー・選択枠と行幅の計測に接続。書体ファイルの配布、文字アニメーションは扱わない。既存試験の古い標準描画6項目・音量常時表示という期待を実機基準に更新。2解像度、比較画像、独立レビュー、CI。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_geometry.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_timeline_diagnostics.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_text_face.gd
allow: prototypes/09_strategy/tests/editor_issue_1644_text_rows.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1644-text-face.md
allow: docs/codex/reports/images/issue-1644-text-face.png
```
