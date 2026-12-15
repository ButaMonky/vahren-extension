# #1645 レイヤー編集のグループ制御(音声)
第1段階 #1563。起点5ca887bd、codex/1645-audio-group。2.1.21aのメニューと説明書575行、隔離実機調査に基づき、空白のメディア追加からグループ制御(音声)の帯、選択と設定欄、下段の範囲表示、取消・やり直しを照合。音の合成や再生処理は対象外。無音隔離2解像度と既存制御帯の回帰、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_control.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_control_ranges.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_audio_group.gd
allow: docs/codex/reports/images/issue-1645-audio-group.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-audio-group.md
```
