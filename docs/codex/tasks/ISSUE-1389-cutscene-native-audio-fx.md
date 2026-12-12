# ISSUE-1389 演出の音声帯に既存C++エフェクトを接続する

担当 Codex。本線 prototypes-02-09、起点 62e40ba8、枝 codex/1389-cutscene-native-audio-fx。#228 で登録済み。

- 演出の音声帯は既存のプレーヤーと素材読み込みを使い、エコー・リバーブ・音程変更を指定順に帯専用のGodotバスへ追加する。左右定位はその後段とする。
- 音声ブロックはミキサーの速度とフレーム数に合わせる。生成したC++の履歴は帯の実行IDに属し、明示シーク・素材変更・再生停止で交換／解放する。連続する分割では使い続ける。
- 文書に任意の音声エフェクトを保存し、既存文書では従来どおり。検査は合成音で下見に使うキャンバスの実PCM、別帯、シーク、保存と移設、従来試験を照合。
- 音声専用C++とそのWindows用ビルドを許可する。Linux配布済みSOは変更しない。作者が決める設定画面は別工程。

```scope
allow: prototypes/09_strategy/native/core/audio_engine.cpp
allow: prototypes/09_strategy/native/core/audio_engine.h
allow: prototypes/09_strategy/native/godot/audio_native.cpp
allow: prototypes/09_strategy/native/godot/audio_native.h
allow: prototypes/09_strategy/native/godot/register_types.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/tests/check_cutscene_native_audio_effects.gd
allow: prototypes/09_strategy/tests/check_cutscene_native_audio_effects.gd.uid
allow: tools/godot_cpp_build_profile.json
allow: .github/workflows/native.yml
allow: docs/codex/reports/2026-12-12_ISSUE-1389-cutscene-native-audio-fx.md
```
