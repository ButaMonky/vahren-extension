# ISSUE-1158 カットシーンで複数の帯を一緒にドラッグする
起点 f2219e8d、Codex、codex/1158-group-drag。親 #1563。作者指定と実機の記録 #1158 に基づく。
選択した帯の本体を移動すると同じ段差・時間差で動く。移動先の固定帯に重なる場合は選択全体を後ろの空きまで進める。必要なら場面を延長。開始前と段範囲外への移動を抑え、移動不能な場合は一部だけ確定しない。ガイド・Esc・一回のUndo/Redo・保存再読込・下見を確認する。単独操作や端の調整、マップイベントは変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/check_issue_1158_group_drag.gd
allow: prototypes/09_strategy/tests/check_issue_1158_group_drag.gd.uid
allow: prototypes/09_strategy/tests/editor_issue_1158_group_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1158_group_drag.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1158-group-drag.md
```
