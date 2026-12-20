# ISSUE-1387: 歌の一時停止から戻るときのBGM速度

- #2509の限定仕様。#228 comment-7862242537 / comment-7882345257、#1387 comment-7780967755。通常同期基準は 11871f79296446147be246f2e114b228a513d09b。
- 歌の間にBGMを「一時停止」する既存動作に限る。歌の自然終了・手動停止の両方で、その一時停止直前の再生速度でBGMを再開する。同じ曲・再開位置・A/B点と既存フェードは保つ。
- 既定1倍、mute/duck/none、BGMの通常開始、音声装置・ミキサー、Native、画面設定、作品データ、保存、現用は対象外。
- 既存のcrossfade合格条件・期待値は変えず、歌の2終了経路と各対照を試験へ追加する。Windows標準サウンドテストの通常スライダーとボタンからPCMを独立対照する。

```scope
allow: prototypes/09_strategy/scripts/audio/audio.gd
allow: prototypes/09_strategy/tests/check_audio_loop_crossfade.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1387-song-pause-resume-speed.md
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/audio/local/**
deny: prototypes/09_strategy/tests/acceptance/**
```