# #1645 L13・L2 レイヤー編集と中間点
#1563 第1段階。[分担](https://github.com/ButaMonky/vahren-extension/issues/1563#issuecomment-7676621278)に基づきレイヤー編集のキー専用段と展開メニューを撤去。段番号と表示行は一対一。子シーンからの復帰も展開状態を持たない。独立した項目別表示とオブジェクトのプロパティキーは維持。

AviUtl2 2.1.21a 実機メニューを独立デスクトップで取得し、P は中間点追加、Shift＋P は削除と確認。押下中はつかんだ点を優先することを付属説明書で照合。開発版では再生位置の表示フレームを使い、同じコマへの重複追加を避ける。押している点を削除すると移動予告も解消。実機での押下中の削除と再描画、作者による操作確認は未了。

## 試験
Godot 4.7.2 隔離画面・無音。1920×1080 と1366×768で中間点の描画を確認。関連301件成功。

|試験|成功|
|---|---:|
|check_issue_1159_timeline_visible_rows|10|
|editor_cutscene_layer_rows|28|
|editor_issue_1554_key_drag_escape|9|
|editor_issue_1619_band_selection|27|
|editor_issue_1645_layer_cursor|28|
|editor_issue_1645_sparse_layers|23|
|editor_cutscene_toolbar|43|
|editor_issue_1645_shift_points|32|
|editor_issue_1645_layer_pan|26|
|editor_issue_1645_frame_range|25|
|editor_issue_1645_open_child|50|

初回の試験コードの型指定を修正。独立レビューで別表示のP操作の欠落、旧ドラッグ状態を参照する範囲選択と右ドラッグのエラーを検出。修正後の関連試験は実行ログも確認し、再レビューで追加の指摘なし。Claudeの設定用PR #1898との結合試験は未了。

![中間点を動かしている間のレイヤー表示](images/issue-1645-midpoint-keys.png)
