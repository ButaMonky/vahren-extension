# #2673 段階2j 報告：動画（コマ送りの素材）

- 仕様書：docs/codex/tasks/ISSUE-2673-stage2-script-draw.md（5章 2j、9章 判断3＝A）
- 変更：`cutscene_script_assets.gd`（素材の読み込み・確かめ・記憶）、`cutscene_script_control.gd`（load の "movie"・"movie.frame"・"movie.info"）、`cutscene_script_render.gd`（そのコマの絵を描く）
- 新規：試験 `tests/cutscene_script_s2_movie.gd`

## できたこと
- 作品のフォルダの中のコマ送り素材（JSON、`cutscene_frame_clip.gd` の valid で確かめる）を動画として読む。シート形式・連番形式の両方
- `obj.load("movie", ファイル[, 秒])`：そのコマを物の画像にし、総時間を返す。秒を省くと物の時刻。総時間を超えたら頭に戻る（コマ送りの物の既定と同じ繰り返し）
- `obj.load("movie.frame", ファイル[, コマ])`：総コマ数を返す。コマ（0 始まり）を渡すとそのコマを物の画像にする
- `obj.load("movie.info", ファイル)`：コマ数・速さ・1 を返す。物の画像は変えない
- mp4・webm など本物の動画、作品のフォルダの外、素材の中の画像が外を指すものは 0（物の画像は変えない）
- 素材は32件まで記憶。読めなかった素材も記憶して毎回読み直さない。記憶には使う欄だけを入れる

## 違い・まだ
- 素材の中の画像の場所は作品のフォルダ基準（JSON のフォルダ基準ではない）
- 本物の動画ファイルは、動画の物が再生につながった後の別の Issue で対応
- 連番でコマごとに画像の大きさが違うと、物の w,h は1コマ目の値のまま

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s2_movie（新規）：成功 98 失敗 0（合格1〜3、外のパスの拒否）
- s2_load 79/0、s2_layer 78/0、s2_frame 73/0、control_api 160/0、cutscene_object_motion_effects 237/0、editor_cutscene_frame_clip 39/0、check_cutscene_object_geometry 10/0
- 独立レビュー：承認（失敗の記憶・記憶の中身・古いコメントの3点を直した）
