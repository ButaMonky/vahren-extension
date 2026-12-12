# ISSUE-1520 演出のFLAC・Wave64・RF64を直接再生する

担当 Codex。起点 0bc7f011、枝 codex/1520-direct-cutscene-audio。親 #1515・#1160。#1514 の変換版は対象外。

- 既存のC++音声デコーダーでFLAC・Wave64・RF64の音源をメモリ展開し、既存の演出下見・通常再生で鳴らす。追加ファイルを生成せず、元の音源を配布に持ち運ぶ。既存WAV・Ogg Vorbis・MP3経路を保つ。
- 演出のドロップ、音声の素材選択、作品検査・修復で扱えるようにする。会話音声選択でも対応形式を共有する。単独の音源ドロップは元音源の長さで音声帯を作る。
- 実音源の取り込み、プレビューで利用するAudioStream、素材位置、保存・移設、元のファイル内容、通常イベント再生を確認。AAC・Opusなど他コーデック、タイトルBGMの登録、波形追加は別作業。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_timeline_diagnostics.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_asset_repair_editor.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
allow: prototypes/09_strategy/tests/editor_cutscene_direct_audio.gd
allow: prototypes/09_strategy/tests/editor_cutscene_direct_audio.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1520-direct-cutscene-audio.md
```