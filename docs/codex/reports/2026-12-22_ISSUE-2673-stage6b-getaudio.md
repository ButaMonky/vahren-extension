# #2673 段階6b 報告：obj.getaudio

- 仕様書：docs/codex/tasks/ISSUE-2673-stage6-shader-audio.md（6b、3.3。8章の10点は作者の決定ですべて A）
- 新規：`cutscene_script_audio.gd`（音の読み込み・混ぜる計算・FFT・上限）、試験 `tests/cutscene_script_s6_audio.gd`（試験の音は試験コードの中で作る）
- 変更：`cutscene_script_control.gd`（Lua の obj.getaudio、run の前後に begin/finish）、`cutscene_sample.gd`（今鳴っている音の帯の一覧 sounding、音の値の計算の切り出し、子画面への実行時だけの sound_scene）、仕様書 3.3 に1行

## できたこと
- `obj.getaudio` の audiobuffer（タイムラインの音の帯を混ぜた音）と、作品フォルダーの wav・ogg・mp3 の指定。pcm・spectrum・fourier など
- 48000 に直線補間でそろえる。分割した帯でも正しい時刻を読む。左右の混ぜ方は下見の音と一致（実際の音の通り道で取った値と比べた）
- 守り：1 文 8 回、1 コマのデコード 2 本まで、覚えは 8 本・合計 256 MiB まで。入らないファイルの帯は帯の並び順で飛ばしてログ 1 回。作品の外・読めない形式（flac・m4a など）は飛ばす。無効にした帯は除く
- 保存形式は不変（sound_scene は実行時の写しだけ）

## 仕様に書かれていない所の決定
- pcm・spectrum は整数に丸める。spectrum は 1024 本。size が 1 未満なら 0, 0
- 新しい音ファイルが 3 本以上ある時、最初のコマは 0, 0（1 コマのデコード上限のため）

## 残した小さい点
- ogg・mp3 と 8/16bit 以外の WAV は Godot の mix_audio で読むため、元の音より 2 サンプル遅れる（補正していない）。ogg・mp3 は試験音を作れないので未試験（同じ道を 32bit float の WAV で確認）
- 帯の一覧は同じコマ・同じ場面なら使い回すので、同じコマの中で場面を書き換えると次のコマまで反映されない
- 上限いっぱい（FFT 8 回 × 帯 32 本）だと約 0.27 秒かかる。上限の数は仮

## 試験（Godot 4.7.2、Linux xvfb。leaked・SCRIPT ERROR なし）
- s6_audio（新規）94/0（9 ファイルの帯、getaudio の併用、読み直しが起きないこと を含む）
- s6_require 88/0、control_api 160/0、control_draw 30/0、object_motion_effects 237/0、s5 の6本、s2〜s4：失敗 0
- 変更前の版でも同じ失敗：editor_cutscene_audio_pan 12 件、editor_cutscene_audio_mix 2 件、cutscene_audio_effects の leaked 警告（レビューで HEAD と比べて確認）。check_audio（時間切れ）、bundled_audio、1569_ogg_waveform、1645_frame_buffer_composite も変更前と同じ（実装者が確認）
- 独立レビュー：要修正1件（音の帯が 9 本以上・256 MiB 超えで無音になる）を直して再レビューで承認
