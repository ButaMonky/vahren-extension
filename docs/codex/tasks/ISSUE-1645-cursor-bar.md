# #1645 レイヤー編集の横バー位置とカーソル
#1563 第1段階、起点83407957。Dot比較02〜04と実機画像を基に、空白・目盛・横倍率のオプションから横バーを倍率ごと上へ移動・復帰し、フレーム幅表示を切り替える。罫線を残し、表示操作で作品・履歴を変えない。2解像度で描画と操作、独立レビュー、範囲検査、CI。設定永続化は含めない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_cursor_bar.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-cursor-bar.md
allow: docs/codex/reports/images/issue-1645-cursor-bar.png
```
