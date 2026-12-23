# ISSUE-1563 上のメニューの灰色の項目（第5弾：カメラ制御の格子・編集視点・クリッピングの視覚化）

#2673 段階6（カメラ制御のスクリプト制御まで）の取り込み後に、表示＞の残り3項目を作った。どれもプレビューの上に線を描くだけで、作品・下見の絵・保存形式は変えない。上のメニューとプレビューの右クリックの両方で同じ切り替え。

## 読み替え
| 項目 | Ex での動き |
|---|---|
| グリッド(カメラ制御)の表示 | 今効いているカメラ制御から見た床（3D の XZ 面、Y=0）の格子。100 px ごと、±1500 px。X 軸は赤、Z 軸は青。カメラの後ろに回った所は描かない |
| 編集視点(カメラ制御)表示 | プレビューの右下に「上から見た図」（舞台の面・カメラの位置・目標点・見えている横の範囲）。カメラ制御が無ければ「カメラ制御なし」。下見の視点そのものは変えない（AviUtl2 の自由な編集視点は作らない） |
| クリッピングオブジェクトの視覚化 | 「上のオブジェクトでクリッピング」で切り抜かれる物を橙、土台の物を水色の点線で囲む（古いクリッピング帯 clip_base も同じ） |

## 作り
- 新規 `cutscene_camera_view_guides.gd`（プレビューの切り抜きの中、XY 格子の上に置く線の部品）。出している間だけ毎コマ描き直す。
- `cutscene_preview_stage.gd` に置き場、`cutscene_main_menu.gd`・`cutscene_preview_context.gd` に切り替えとチェック。

## 試験（Linux Godot 4.7.2、xvfb）
- 新規 editor_cutscene_camera_view_menu 17/17（3項目が押せる切り替え、格子の赤と青の線が画面に出る、チェック、上から見た図にカメラと目標点、図の範囲、片方だけ消す、全部消すと描き直しも止まる、クリッピングの組、右クリックから出す、橙と水色の点線、作品を変えない）。
- 既存：main_menu 96、preview_context 315、scrub_menu 238、popup_shortcut_hints 101、layer_view_menu 62、popup_style 24、app_menu 46、file_menu 26、media_menu 37、playback_menu 11、monitor_volume 315、export_menu 30、camera_control 66、object_switches 53 はすべて成功。
- editor_issue_1563_menu_settings（1件「オブジェクト追加メニューの設定 の項目数 150」）と editor_cutscene_camera_path（「再生すると通常の画角に戻る」ほか）は、変更前の prototypes-02-09（3b4f2c9）でも同じく失敗する。

## 残り
- 「レイアウトを作成」（cutscene_panel_layout.gd の担当の確認が先）。
