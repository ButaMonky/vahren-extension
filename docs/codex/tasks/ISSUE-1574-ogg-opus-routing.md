# #1574 Ogg OpusをVorbis波形処理に渡さない
起点4d93063d、Codex、親 #1563。追加音声の既存判定を再利用。Opus直接再生、Vorbis波形を保ち、配布検査でデコードエラーを出さない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_waveform.gd
allow: prototypes/09_strategy/tests/editor_cutscene_bundled_audio.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1574-ogg-opus-routing.md
```
