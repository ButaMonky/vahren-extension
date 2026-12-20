# #2673 段階2f 報告：文字（setfont・getfont・load("text")）

- 仕様書：docs/codex/tasks/ISSUE-2673-stage2-script-draw.md（5章 2f）
- 変更：`cutscene_script_assets.gd`（書体の用意・本文の印の読み取り・行への並べ方と大きさ・測る道具）、`cutscene_script_render.gd`（文字を描く回、影・縁取り）、`cutscene_script_control.gd`（setfont・getfont・load("text")・load("text.layout")）、`cutscene_object_motion_effects.gd`（テキストの物の印。仕様書の触るファイルに追記）
- 新規：試験 `tests/cutscene_script_s2_text.gd`

## できたこと
- `obj.setfont(名前, 大きさ, 装飾, 色1, 色2, 太字, 斜体, 字間, 行間)`・`obj.getfont()`
- `obj.load("text", 本文, 速さ, 時間, 揃え)`（1文字ずつ出す、揃え0〜8）と `obj.load("text.layout", …)`（大きさだけ返す）
- 本文の印 `<#色>` `<#>` `<s大きさ,書体>` `<s>` `<<`
- 書体ファイルは作品のフォルダの中だけ（resolve を通す）、64 MiB まで、合計 256 MiB まで
- 測る大きさと描く大きさは同じ計算の結果を使う

## 違い・まだ
- 文字の描き方は canvas から借りず、assets 側に既定の書体一覧と縁取り・影の割合を持つ（今のテキストの物と二重。見た目は近いが完全一致ではない）
- 縦書き（揃え 9〜17）は横書きの近い揃えで代用。`<w>`・`<p>` の印は読まない
- テキストの物の上では `load("text")` は false（AviUtl と同じ）

## 独立レビューの指摘と直し
- 生の改行を "\n" に、区間の数（1行1024）と書体の合計の上限、setfont の inf・nan・巨大な数、太字・斜体の端が切れない余白

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s2_text（新規）：成功 76 失敗 0
- s2_load 79/0、s2_buffers 90/0、s2_poly 85/0、s2_draw 68/0、control_api 160/0、control_draw 30/0、motion_effects 237/0、unified_band_effects 50/0
