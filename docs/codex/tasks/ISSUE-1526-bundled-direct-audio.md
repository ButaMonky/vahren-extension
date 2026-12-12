# ISSUE-1526 配布プレーヤーで元の追加音声を再生する

担当 Codex。起点 865cfe08、枝 codex/1526-bundled-direct-audio。親 #1515、関連 #1160・#1520。

- AAC・M4A/ALAC・Ogg Opus・AIFF・CAF・WMAなどを演出で直接扱う。Ogg Vorbisと既存形式の経路を維持。元のファイルをそのまま持ち運び、再生・検査でメモリ上にだけPCMを展開する。
- 上流の固定ソースから必要な音声機能だけのFFmpegを組み立て、Windows配布ZIPへソース・ライセンス・再ビルド手順と同梱。ゲームではWindows配布に含まれる実行ファイルを絶対パスで呼び出す。既存本体のC++やライブラリを変えない。開発環境からの試験は明示した実行ファイルを使用。
- 実コーデックで下見、長さ、元のバイト列のまま移設、通常イベントのPCMを照合。Windowsの既定の同梱パスで試験する。配布用FFmpegの動作確認をCIで行う。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_timeline_diagnostics.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_external_audio.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_external_audio.gd.uid
allow: prototypes/09_strategy/tests/editor_cutscene_bundled_audio.gd
allow: prototypes/09_strategy/tests/editor_cutscene_bundled_audio.gd.uid
allow: tools/release/build_audio_decoder.sh
allow: tools/release/build_release.sh
allow: tools/release/はじめに.txt
allow: .github/workflows/audio-decoder.yml
allow: docs/codex/reports/2026-12-12_ISSUE-1526-bundled-direct-audio.md
```