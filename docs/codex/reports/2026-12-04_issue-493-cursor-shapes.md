# #493（一部）カーソルの形の決まりと、ギミックの台本・ミニマップ

- 担当：Claude
- 起点：5c136bd
- ブランチ：claude/cursor-shapes

## 変えたこと
- docs/editor-cursor-rules.md：カーソルの形の決まり（押せる＝指、移動＝十字の矢印、つかんでいる間＝つかむ手、左右・上下・角＝矢印、描く＝十字）と作り方、済み・残りの一覧。
- ギミックの台本の時間軸：マウスを動かすたびに、押したときと同じ判定（新しい hit_kind）でカーソルとツールチップを変える。帯の中＝移動、帯の終わりと◆＝左右の矢印、それ以外＝ふつうの矢印。帯をつかんでいる間はつかむ手、離すと移動に戻す。
- ミニマップ：ふだんは指とツールチップ、つかんでいる間はつかむ手。

## 変えたファイル
- docs/editor-cursor-rules.md（新規）
- prototypes/09_strategy/scripts/editor/timeline_view.gd
- prototypes/09_strategy/scripts/minimap.gd
- prototypes/09_strategy/tests/editor_cursor_shapes.gd（新規）

## 試験（Linux）
- editor_cursor_shapes 11/0（新規）
- editor_gimmick_timeline_modes 13/0

## 残り（#493 は開いたまま）
- 戦略地図の拠点や道、カーブの点、演出のカメラの注目点と枠の角、断面の窓、物の道具、演出の目印（演出は #492 の後）。

## 未確認
- 実際のマウスでのカーソルの見た目（Windows）。
