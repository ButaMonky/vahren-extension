# ISSUE-1387 BGMのA/Bリピートの周回を滑らかにつなぐ

起点は prototypes-02-09 の cc2589330939a363ea045e227ec096e4b5b4fb4e。作者が C++ の処理、既存サウンドテストへの接続、保護対象の正式仕様書の登録を承認した。画面の配置・操作と、演出の個別音声エフェクトは別途扱う。

## 仕様と受入

- 共通 Audio の BGM で有効な開始 A・終了 B を使うとき、初回は既存の開始位置から進み、B→A の周回を毎回滑らかにつなぐ。PCM のフレームで B-A の周期を保ち、曲・区間へ移る既存フェード、音量、パン、速度、シーク、BUS 効果は使い続ける。
- C++ の新しい指定は秒単位のクロスフェード長で、未指定・無効値・0 は従来動作。既存の BGM の区間指定に使用する。A の手前を素材から読めるときは B の直前に短く重ね、A に戻る。A が素材先頭なら B 以後の継続を利用できる場合に A の直後へ重ねる。両方が素材端のときは、ごく短いフェードで境界を静かにつなぎ、ループ周期を維持する。有効区間が短いときは処理幅を縮め、区間設定が成立しないときは既存処理に従う。
- ファイルを改変しない。通常はストリームで処理し、追加で読むPCMは境界の短い区間に限る。再生コールバックで動的にメモリを割り当てず、PCM 入力へ新しい区間や seek が反映された後は、前の設定の境界サンプルを混ぜない。miniaudio のミキサーが反映前に先読みした音は既存と同じ順に消費される。
- 既存の戦略と戦闘の BGM、既存のサウンドテストの区間試聴は共通 Audio を使う。演出の独立したプレイヤー、画面、作品の保存形式には変更を加えない。配布に含む Windows の通常DLLは既存手順で組み立てる。Linux .so の変更は行わない。

## 実装・検証の順番

1. 合成PCMを使って AudioEngine を offline（noDevice）で動かす回帰試験を先に追加。現行の周回の不連続を再現する。複数周回、正確な周期、A=0、B=EOF、極短区間、無効・無指定、seek と区間変更を確認する。
2. ストリームのPCM境界に C++ の処理を追加し、同じ試験と既存オフライン Audio 試験を確認する。ループしない声や効果音に影響がないことを確認する。
3. 既存 GDExtension の再生オプションと Audio の BGM の開始・区間切替から設定を渡す。Windows DLL の通常ビルド、範囲検査、既存7照合、実装と独立したレビューを行い報告する。ユーザーの通常PCでは画面と音声機器を使用しない。

## 変更範囲

```scope
allow: prototypes/09_strategy/native/core/audio_engine.cpp
allow: prototypes/09_strategy/native/core/audio_engine.h
allow: prototypes/09_strategy/native/core/audio_loop_source.cpp
allow: prototypes/09_strategy/native/core/audio_loop_source.h
allow: prototypes/09_strategy/native/godot/audio_native.cpp
allow: prototypes/09_strategy/native/godot/audio_native.h
allow: prototypes/09_strategy/scripts/audio/audio.gd
allow: prototypes/09_strategy/tests/check_audio_loop_crossfade.gd
allow: prototypes/09_strategy/tests/check_audio_loop_crossfade.gd.uid
allow: prototypes/09_strategy/tests/native/check_audio_loop_crossfade.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/reports/2026-12-12_ISSUE-1387.md
deny: prototypes/09_strategy/native/third_party/**
deny: prototypes/09_strategy/native/SConstruct
deny: prototypes/09_strategy/bin/*.so
deny: prototypes/09_strategy/data/audio/local/**
deny: prototypes/09_strategy/tests/acceptance/**
```

[ISSUE-1387](https://github.com/ButaMonky/vahren-extension/issues/1387)
