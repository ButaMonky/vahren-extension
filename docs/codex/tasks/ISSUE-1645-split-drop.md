# #1645 分割片を単独で動かす
第1段階。wave1226 a89b7f5f。AviUtl2 2.1.21aのオブジェクト分割後の片方を同じ段の隣の先へ、または別段へ移す。分割グループ内の重なりは禁止のまま、最も近い置き場所を案内し確定。長さ、キー、元に戻す操作を確認。端伸縮・再生処理・保存形式は変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_lane_drop.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_split_drop.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-split-drop.md
allow: docs/codex/reports/images/issue-1645-split-drop.png
```
分割片を追い越した接点でも、移動差が境界から計算されたときは丸めで重ならないようにする。
