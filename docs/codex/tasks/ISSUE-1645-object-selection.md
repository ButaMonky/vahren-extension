# #1645 #1641 レイヤー編集の複数選択と現在フレームの順逆送り
#1563 第1段階、87d27ac2。AviUtl2 2.1.21a実機採取済みメニュー41235～41238と41245～41246、説明書199～201行に対応。帯選択・鍵・グループ処理を共用し、時間軸フォーカス時Tab/Shift+Tabで現在フレームの段を順逆送り。表示コマの境界、選択変更、入力フォーカス、作品と履歴の維持を2解像度で確認し独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_selection.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_object_selection.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-object-selection.md
allow: docs/codex/reports/images/issue-1645-object-selection.png
```
