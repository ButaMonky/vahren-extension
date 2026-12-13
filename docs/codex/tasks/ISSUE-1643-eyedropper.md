# #1643 #1642 色欄と色設定のスポイト
#1563 第1段階。AviUtl2の文字色設定画像に合わせ、色コード横と色設定見出しにスポイトを配置。対象はカットシーン編集画面内（プレビュー、開いたパネル）。選択位置のRGBを現在の色に反映し透明度を保持。Esc・右クリックで中止、選択変更時は解除。キー間の誤編集を防ぐ。2解像度で画面と操作、取り消しを確認。OS全体の採色、パレット管理は対象外。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_detail_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_color_row.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_eyedropper.gd
allow: prototypes/09_strategy/tests/editor_issue_1643_eyedropper.gd
allow: docs/codex/reports/images/issue-1643-eyedropper.png
allow: docs/codex/reports/2026-12-13_ISSUE-1643-eyedropper.md
```
