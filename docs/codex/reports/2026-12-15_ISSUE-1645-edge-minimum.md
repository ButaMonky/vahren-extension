# #1645 帯を最短まで縮める操作

2026-12-15 Codex。第1段階、C:/Users/Saito/.codex/worktrees/wave1226/vahren-extension、prototypes-02-09 起点 fc76c495、codex/1645-edge-minimum。docs/codex/tasks/ISSUE-1645-edge-minimum.md は 816e4c8e、実装・試験は本報告と同じコミット。提出後にPR番号を #228 へ記録。

## 計測と修正

- 隔離した AviUtl2 2.1.21a 実機で1px/コマ。40〜47と40〜51の帯を左端から右へ15px縮めると47と51の各1コマ、40〜47を右端から左へ15px縮めると40のみ。手元の矩形選択344〜346の保存結果。
- [修正前の再現](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7724748766)。丸めた値は72件成功したが、整数化前では62成功10失敗。最小0.01秒を適用したため60fpsでは0.6コマしか残らず、開始が47.4コマにずれた。
- prototypes/09_strategy/scripts/strategy/cutscene_editor.gd の単独・共有境界のドラッグで、固定した端から1コマの位置を限界にする。1コマ未満の帯を引き延ばさない。キー・中間点などの制約も維持。数値欄の秒入力は対象外。公開関数の追加なし。
- 独立レビューで、共有端の最小長の丸め補正により60コマからの帯が61コマにも残る可能性を指摘された。1コマ分の制限を従来の秒数の補正と分け、整数コマの境界に戻した。再レビューで必須指摘なし。

## 試験

prototypes/09_strategy/tests/editor_issue_1645_edge_minimum.gd を追加。隔離窓で Godot 4.7.2、gl_compatibility、Dummy。1920×1080と1366×768。入力イベントで幅8と12の左右を操作し、ガイド、確定値、共有端の連動、1コマだけ表示、取消を確認。10か所の開始位置で境界値を厳密に比較した。
res://tests/editor_issue_1645_ 以下の .gd を --script で実行。edge_minimum 109、shared_edge 46、edge_points 448、edge_hit 196、split_resize 114。計913件成功、失敗0。
実機は図形、開発版は文字帯。比較対象は端の操作とコマ数。実機の全素材・全倍率と作者手操作は未確認。
