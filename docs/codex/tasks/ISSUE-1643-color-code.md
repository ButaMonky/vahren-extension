# #1643 #1642 色コードの直接入力
#1563 第1段階。AviUtl2 2.1.21aの同梱説明書と文字色画面に従い、色行のコード部分から直接入力して色設定と下見に反映。既存の色設定同様に6桁は透明度保持、8桁は透明度も指定。Enterとフォーカス移動で確定、Escで中止。色見本・スポイトの操作を保ち、キー間や対象変更時の誤編集を防ぐ。2解像度で表示、操作、取り消しを確認。パレット、複数選択は別作業。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_color_row.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_color_picker.gd
allow: prototypes/09_strategy/tests/editor_issue_1643_color_code.gd
allow: docs/codex/reports/images/issue-1643-color-code.png
allow: docs/codex/reports/2026-12-13_ISSUE-1643-color-code.md
```
