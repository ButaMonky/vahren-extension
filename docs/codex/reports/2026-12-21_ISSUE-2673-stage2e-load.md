# #2673 段階2e 報告：図形・画像の読み込みと安全の決まり

- 仕様書：docs/codex/tasks/ISSUE-2673-stage2-script-draw.md（5章 2e、判断4A：作品のフォルダの中だけ）
- 新規：`scripts/strategy/cutscene_script_assets.gd`（resolve・画像の読み込みと共有の記憶・ヘッダーで大きさを測る・Lua から呼ぶ測る道具）、試験 `tests/cutscene_script_s2_load.gd`
- 変更：`cutscene_script_control.gd`（測る道具を Lua に渡す、1回の文で256回まで）、`cutscene_script_render.gd`（読み込んだ絵 kind "texture" を描く）、`cutscene_canvas.gd`（present で記憶を空に）、`cutscene_object_motion_effects.gd`（obj.w・obj.h の最初の値）、`tests/cutscene_script_control_api.gd`（2a の copybuffer "image:" の試験で一時ファイルを作るよう直した。期待は同じ）

## できたこと
- `obj.load("figure", …)`・`obj.load("image", ファイル)`・`copybuffer(…, "image:ファイル")`。測れない・読めないときは false を返し、物の画像を変えない
- 読める場所は作品のフォルダ（今は data/strategy）の中だけ。外の絶対パス・//server・.. で上がる・ドライブ名以外の :・部品の末尾が . か空白・許可外の拡張子を断る
- 大きすぎるファイル（64 MiB）・画像（縦横 4096）は、デコードする前にヘッダーで断る（png・jpeg・bmp・tga・webp・svg）
- obj.w・obj.h：画像・図形・立ち絵・メッセージ窓などの大きさ（文字とコマ送りは 2f 以降）

## 限界・違い
- シンボリックリンクの先は確かめない（今の bundled_path.gd と同じ限界）
- svg は width・height がこの順で数値（単位なしか px）のものだけ。測れなければ断る
- SVG を図形として読むときは、色・大きさの引数を使わず元の大きさで描く

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s2_load（新規）：成功 79 失敗 0（独立レビューの指摘で webp・svg の上限・名前の末尾・警告の上限を足した）
- s2_buffers 90/0、s2_poly 85/0、s2_draw 68/0、control_api 160/0、control_draw 30/0、motion_effects 237/0、unified_band_effects 50/0
