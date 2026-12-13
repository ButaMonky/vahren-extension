# #1645 レイヤー編集のホイール
#1563 第1段階、1a89e576。AviUtl2 2.1.21a 実測に合わせ、通常とShiftは100px分をコマ単位で横送り、段名またはAltは1段、Ctrlは再生線基準で次の倍率へ。従来のポインター基準試験を再生線基準に修正。2解像度で入力、関連試験と独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_wheel.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_wheel.gd
allow: prototypes/09_strategy/tests/editor_cutscene_timeline_pointer.gd
allow: docs/codex/reports/images/issue-1645-layer-wheel.png
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-wheel.md
```
