# #1645 帯をつかんだ位置と移動先のフレーム
#1563 第1段階。29842f6d 起点。AviUtl2 2.1.21a 実機で左端・右端・中央を3倍率で移動。固定倍率は押下と移動先のフレーム差を使う。全体表示では座標の丸めで7秒が6.99秒になる現象を解消。Shiftで端から帯全体を移動する仕様と目印への吸着を維持。
実機の移動量、予告・確定・取り消し、字幕の終端、関連試験と描画を確認。独立レビュー後に範囲検査とCI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_drag_frames.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-drag-frames.md
allow: docs/codex/reports/images/issue-1645-drag-frames.png
```
