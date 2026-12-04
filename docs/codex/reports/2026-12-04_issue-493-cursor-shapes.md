# #493（一部）カーソルの形の決まりと、ギミックの台本・ミニマップ

- 担当：Claude
- 起点：5c136bd
- ブランチ：claude/cursor-shapes

## 変えたこと
- docs/editor-cursor-rules.md：カーソルの形の決まり（押せる＝指、移動＝十字の矢印、つかんでいる間＝つかむ手、左右・上下・角＝矢印、描く＝十字）と作り方、済み・残りの一覧。
- ギミックの台本の時間軸：押したとき（_press）と乗せたとき（update_cursor）が同じ判定関数 _hit を使う（行は1回だけ求める）。マウスを動かすたび、離したとき（離した位置で判定し直す）、拡大・スクロールしたとき（止めたマウスの下で判定し直す）にカーソルとツールチップを変える。帯の中＝移動、帯の終わりと◆＝左右の矢印、それ以外＝ふつうの矢印。帯をつかんでいる間はつかむ手、離すと移動に戻す。
- ミニマップ：ふだんは指とツールチップ、つかんでいる間はつかむ手。

## 変えたファイル
- docs/editor-cursor-rules.md（新規）
- prototypes/09_strategy/scripts/editor/timeline_view.gd
- prototypes/09_strategy/scripts/minimap.gd
- prototypes/09_strategy/tests/editor_cursor_shapes.gd（新規）

## 試験（Linux）
- editor_cursor_shapes 20/0（新規。欄の外（右・下・左）で離す、欄の中へ戻る、乗せたカーソルと押したときの操作の一致、行の名前の上で離す、止めたマウスでの拡大を含む）
- editor_gimmick_timeline_modes 13/0、editor_gimmick_ensemble_preview 5/0、editor_gimmick_seek_state 25/0

## 残り（#493 は開いたまま）
- 戦略地図の拠点や道、カーブの点、演出のカメラの注目点と枠の角、断面の窓、物の道具、演出の目印（演出は #492 の後）。

## 未確認
- Windows のエディターで通常のマウス入力を使った確認（◆・帯の端・帯の中でのカーソルと動作の一致、ドラッグの終わり・欄の外へ出て戻る、ミニマップでの表示位置の移動）。試験は update_cursor・_press・_release・_gui_input を直接呼んでいる。
- マウスを乗せたハンドルの強調表示は入れていない（#493 の残り）。
