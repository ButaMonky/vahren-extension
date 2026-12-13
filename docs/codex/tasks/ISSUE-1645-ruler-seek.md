# #1645 目盛りと指定時間に移動
#1563 第1段階、起点ae3d0a2f。実機比較05・06。編集メニューと目盛りから秒・0起点フレームが連動するモーダルを開き、確定で再生位置のみ移動。表示は1起点のまま。長さ変更と窓の描画を共通化。主・小目盛りの長さと端の色を実機に合わせる。2解像度で操作と描画、関連回帰、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_length_dialog.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_time_dialog.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_seek_dialog.gd
allow: prototypes/09_strategy/tests/editor_issue_1641_popup_style.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_ruler_menu.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-ruler-seek.md
allow: docs/codex/reports/images/issue-1645-ruler-seek.png
```
