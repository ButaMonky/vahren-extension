# #2673 段階4a 報告：obj.effect の対応表の係

- 仕様書：docs/codex/tasks/ISSUE-2673-stage4-effect.md（新規。4a、3章・4章。9章の12点は作者に相談中で、おすすめ A で作成）
- 新規：`cutscene_script_effects.gd`（対応表の係）、試験 `tests/cutscene_script_s4_names.gd`
- 変更：`cutscene_script_control.gd`（`effect_item` の中身を `ScriptEffects.item_of` に任せる1行）、`cutscene_object_filter_chain.gd`（大きさの計算の本体を `static func grown_rect` に出し、`_rects` はそれを呼ぶだけ）

## できたこと
- 効果を「絵の効果 51種／動きの効果 23種／写しの効果 9種／この作品に無い効果 27種」に分ける表（名前は全部どれか1つにだけ入る）
- 旧 AviUtl の効果名・項目名・番号で選ぶ形（アニメーション効果・カメラ効果）の読み替え。設定ファイルにある分は資料と1行ずつ一致を確かめた。シャドー・画像ファイル合成は推測の目安
- 選択肢は「効果/項目」ごとの並び、色は数でも6桁の16進の文字でも受ける
- ファイルを指す項目（パターン画像・画像）は必ず作品フォルダの中かを確かめる。それ以外の文字の項目には、スクリプトの文字を入れない
- 効果で絵が大きくなる時の大きさを外から計算できる（`grown_rect`、直す前と10種一致）

## 注意（この段階だけの状態）
- 4a は対応表だけ。effect を呼んだ時の道の分け方は 4b、途中の effect を描き手で掛けるのは 4d
- 色の項目は6桁の16進だけを通すので、以前は入っていた "#ff0000" のような文字は無視される（仕様どおり）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s4_names（新規）：成功 212 失敗 0
- control_api 160/0、control_draw 30/0、cutscene_object_motion_effects 237/0、cutscene_unified_band_effects 50/0、s2_draw 68/0、s2_buffers 90/0、s3_pixels 80/0、s3_draw 34/0、s3_readback 70/0
- 効果の部品の既存の試験：object_filters 系7本、camera_effects、camera_lights、filter_objects_render、layer_effect_bands、object_copies、check_cutscene_effect_sweep：変更前と同じ
- 独立レビュー：承認
