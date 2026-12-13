# #1645 クリッピングの組を同じ段で時間をずらして貼る
#1563 第1段階。8437db3d。導入版実測。カーソル段の貼り付けは移動先の時刻でクリッピング参照を検査する。別時刻の組を維持。同時刻に描画順が崩れる場合と参照先欠落は拒む。段指定なしの代替配置を維持。2解像度、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_clipboard.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_clip_paste.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-clip-spans.md
allow: docs/codex/reports/images/issue-1645-clip-spans.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
```
