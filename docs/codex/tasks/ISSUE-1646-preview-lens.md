# #1646 プレビュー編集の虫眼鏡
#1563 第1段階 起点610d3c32。[Dot調査](https://github.com/ButaMonky/vahren-extension/issues/1646#issuecomment-7675441913) と 2.1.21a 同梱説明書。右クリック8項目・チェック、左押下で倍率表示と上下ドラッグ、右ドラッグと映像上の中ドラッグでパン。通常ホイールでコマ移動、Ctrl併用でポインタ基準の拡縮。収まる軸は中央、はみ出す軸は端で制限。別窓・2解像度の描画と入力・既存倍率と操作列・独立レビュー・範囲検査・CI。カメラ経路専用操作と作品データは変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_row.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_lens.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
allow: prototypes/09_strategy/tests/editor_issue_1646_preview_lens.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1646-preview-lens.md
allow: docs/codex/reports/images/issue-1646-preview-lens.png
```
