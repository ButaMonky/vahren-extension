# #1645 #1641 同じレイヤーの前後オブジェクト選択
#1563 第1段階、81891e1e。AviUtl2 2.1.21aを分離デスクトップで実測。実機メニュー名とピリオド・カンマで同段の隣を選び先頭へ移動。端と未選択時は維持。Tabの循環と区別し、選択部品を共用。実機のカーソル・選択の記録と開発版2解像度、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_selection.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_adjacent_object.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-adjacent-object.md
allow: docs/codex/reports/images/issue-1645-adjacent-object.png
```
