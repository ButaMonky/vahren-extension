# #1645 複数の帯を別段に運ぶときの前後の空き比較
第1段階 wave1226 06fed78c。AviUtl2 2.1.21aで複数選択の段移動を再測定。全員が収まる近い空きへ移し、同距離なら後方。固定帯と選択内の時間差を保つ。#1158 の後方延長ケースと目印の吸着解除は入力位置を分けて前後両方検証する。同じ段の横移動・複写・素材配置は変えない。
```scope
allow: prototypes/09_strategy/tests/check_issue_1158_group_drag.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_multi_lane_drop.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-multi-lane-drop.md
allow: docs/codex/reports/images/issue-1645-multi-lane-drop.png
allow: prototypes/09_strategy/tests/editor_issue_1158_group_drag.gd
allow: prototypes/09_strategy/tests/editor_cutscene_band_marker_snap.gd
```
段移動の呼び出し元ではなく共通計算の段差で分ける。計算試験にも同じ位置で前方に入る例と後方へ延ばす例を設ける。
