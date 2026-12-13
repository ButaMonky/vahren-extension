# #1645 オブジェクトを同じ時刻の空き段へ複製
#1563 第1段階。a41acd7d起点。AviUtl2 2.1.21a実機の配置結果を比較し、Ctrl+D、編集メニュー、右クリックの「複製」で時刻・段差・再生位置を保持する。複製側を選択し、設定欄の対象を合わせる。通常のコピーと貼り付けは維持し、組や素材参照を保つ。旧試験の時刻想定を実機どおりの段配置に変更。操作と描画、取り消し、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_clipboard.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_duplicate_bands.gd
allow: prototypes/09_strategy/tests/editor_issue_1616_band_commands.gd
allow: prototypes/09_strategy/tests/editor_issue_1621_band_groups.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_menu.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-duplicate-bands.md
allow: docs/codex/reports/images/issue-1645-duplicate-bands.png
```
