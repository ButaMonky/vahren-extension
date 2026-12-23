# ISSUE-1563 上のメニューの灰色の項目（第5弾：カメラ制御の格子・編集視点・クリッピングの視覚化）

#2673 段階6（カメラ制御のスクリプト制御まで）の取り込み後に、表示＞の残り3項目を作った。どれもプレビューの上に線を描くだけで、作品・下見の絵・保存形式は変えない。上のメニューとプレビューの右クリックの両方で同じ切り替え。

## 読み替え
| 項目 | Ex での動き |
|---|---|
| グリッド(カメラ制御)の表示 | 下見が今のコマで使ったカメラ制御から見た床（3D の XZ 面、Y=0）の格子。100 px ごと、±1500 px。X 軸は赤、Z 軸は青。カメラの後ろに回った所は描かない。既定のカメラ（Y=0 から真横に見る）では床が1本の線に見える |
| 編集視点(カメラ制御)表示 | プレビューの右下に「上から見た図」（舞台の面・カメラの位置・目標点・見えている横の範囲）。カメラ制御が無ければ「カメラ制御なし」。下見の視点そのものは変えない（AviUtl2 の自由な編集視点は作らない） |
| クリッピングオブジェクトの視覚化 | クリッピングオブジェクト（見出しの切り替え。形の物は下見に出ない）の形を橙、切り抜かれる物を水色の点線で囲む。下見が今のコマで実際に組にしたものだけ |

## 作り
- 新規 `cutscene_camera_view_guides.gd`（プレビューの切り抜きの中に置く線の部品）。作品の絵は重なり順で z_index を使うので、線は z_index を最大近くにして上に出す。出している間だけ毎コマ描き直す。
- カメラは下見と同じものを描くため、`cutscene_sample.gd` の1コマの結果に、カメラ制御があるときだけ `camera_states`（下見が使ったカメラの状態）を足した（時間制御・非表示の段・待ちの時計・画像合成の中のカメラの扱いが下見と同じになる。カメラの台本をもう一度走らせない）。保存形式は変えない。
- 線の座標は、下見の絵と同じく従来のカメラ帯（ズーム・揺れ・経路編集の俯瞰）も掛ける。
- `cutscene_preview_stage.gd` に置き場、`cutscene_main_menu.gd`・`cutscene_preview_context.gd` に切り替えとチェック。

## 試験（Linux Godot 4.7.2、xvfb）
- 新規 editor_cutscene_camera_view_menu 21/21（3項目が押せる切り替え、格子の赤と青の線が画面に出る、チェック、上から見た図にカメラと目標点、下見と同じカメラの位置、図の範囲、下見で隠したカメラ制御は描かない、片方だけ消す、全部消すと描き直しも止まる、クリッピングオブジェクトの組、右クリックから出す、橙と水色の点線、作品の中身が変わらない、線が絵より上）。
- 独立レビューの指摘（線が絵の下に隠れる・下見と違うカメラを描く・隠した段のカメラ・「クリッピングオブジェクト」の意味の取り違え・従来のカメラ帯の倍率）を直した。
- `cutscene_sample.gd` を変えたので、演出の計算の試験も回した：check_cutscene_camera_path 16、camera_shake 18、compositions 23、markers 19、particle_bursts 31、run_during_wait 15、expression_bone_emitter 7、cutscene_camera_effects 24、camera_lights 91、script_s6_camera 94 はすべて成功。editor_cutscene_camera_shake（29 成功・2 失敗）は変更前の基準でも同じ。
- 既存：main_menu 96、preview_context 315、scrub_menu 238、popup_shortcut_hints 101、layer_view_menu 62、popup_style 24、app_menu 46、file_menu 26、media_menu 37、playback_menu 11、monitor_volume 315、export_menu 30、camera_control 66、object_switches 53 はすべて成功。
- editor_issue_1563_menu_settings（1件「オブジェクト追加メニューの設定 の項目数 150」）と editor_cutscene_camera_path（「再生すると通常の画角に戻る」ほか）は、変更前の prototypes-02-09（3b4f2c9）でも同じく失敗する。

## 残り
- 「レイアウトを作成」（cutscene_panel_layout.gd の担当の確認が先）。
