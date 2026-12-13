# #1645 #1641 フレーム範囲の端の交差時に実機の選択に合わせる
#1563 第1段階、62323216。2.1.21a実機のselect.start/end実測に基づき、開始を終了より後に指定すると場面末尾、終了を開始より前に指定すると場面先頭が反対端となる。同時刻なら1コマ。#1726の未照合の仮期待値を実測に置換し逆方向と等号と移動を追加。2解像度、独立レビュー、Shift選択は維持。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_frame_range.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_view_menu.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-range-crossing.md
allow: docs/codex/reports/images/issue-1645-range-crossing.png
```
