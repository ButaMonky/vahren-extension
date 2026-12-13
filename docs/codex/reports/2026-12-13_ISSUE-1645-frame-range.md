# #1645 フレーム範囲選択
#1563 第1段階。ba70995d。実装済みの範囲は目盛りとキーによる表示フレーム選択と解除。AviUtl2 2.1.21a同梱説明書115～116行のShiftで表示フレーム移動・上部表示ダブルクリック解除、style.confのFrameRangeSelectとFrameRangeOutsideに基づく。開発版では現在位置からShift＋目盛りのクリック・ドラッグ、Shift＋左右・Home・Endで終点を変更。目盛りの上15pxに表示。起点・高さ・キーごとの実機挙動は未照合。範囲に対する切り取り・再生は未対応。作品と履歴に含めず、表示状態と描画はcutscene_frame_range.gdに分離。

Godot 4.7.2 分離デスクトップ・音声Dummy。1920×1080と1366×768。入力イベントで正逆選択、縦スクロール後の解除、先頭・末尾、別の場面での解除。1920で描画2色を画素検査。独立レビューで指摘された4.15秒×60の誤差を補正し249コマ目が末尾になることを確認。構文3ファイル成功。editor_issue_1645_frame_range 25、editor_cutscene_toolbar 40、editor_cutscene_marker_drag_escape 9、editor_issue_1645_layer_scroll 14、editor_issue_1645_layer_drag_scale 26、計114成功、失敗0。

![開発版で1秒から5秒まで選択](images/issue-1645-frame-range.png)
