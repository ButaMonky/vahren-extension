# 固定範囲技の連続発動

## 1. まとめ

戦略の「技を作る…」で、範囲技が同じ地面の円に1〜8回作用するように設定できる。下見のタイムラインで全回の位置を選び、逆に動かしてもその時点の判定に戻る。通常戦闘では回ごとに円が光り、そのとき円に触れている敵へ一度ずつ命中する。

| 確認項目 | 結果 |
| --- | --- |
| 制作と保存 | 初回までの溜め、回数、発動の間隔を設定し、保存と開き直しで保持 |
| 下見 | タイムラインの印をクリックして該当の発動へ移動。逆向きの操作でも判定の表示を再現 |
| 通常戦闘 | 円はその場に残り、敵が出入りしても発動時点の位置で判定。命中はユニット番号順 |
| 中断と景観 | 術者が倒れた時や地図を切り替えた時は残りを中断。景観物に渡す範囲も発動ごとに1回 |
| 既存の技 | 回数を省略すると従来通り1回。照合値7本は完全一致 |

![三回目の発動を表示する通常戦闘の画面](images/area-pulse-battle.png)

## 2. 変更したファイル

- `combat_skill.gd` と `strategy/combat_skill_editor.gd` に回数・間隔の保存と時間表示を追加した。
- `battle_sim.gd` は兵種の登録直後に `set_area_burst_repeat(type, count, interval)` を使う。連続発動の機能を持つ戦闘ライブラリだけに設定を渡す。
- `battle_view.gd` では戦闘の各刻みの発動を受け取り、一瞬光る円を地表に沿わせる。
- `native/core/battle_core.cpp`、`battle_core.h`、`native/godot/battle_native.cpp`、`battle_native.h` に連続発動の登録と処理を追加した。Windows用の正式版DLLを更新した。
- `check_area_pulse.gd`、`check_area_pulse_editor.gd`、`editor_area_pulse_battle_view.gd` で計算、制作、通常戦闘を確かめる。

## 3. 確認

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 連続発動の計算 | 12 | 0 | |
| 連続発動の制作 | 12 | 0 | |
| 通常戦闘の表示（1920×1080で起動） | 6 | 0 | |
| 既存の範囲技の計算 | 20 | 0 | |
| 既存の範囲技の制作 | 18 | 0 | |
| 決定性 | 合格 | 0 | `cb28a9fe94cc8b20` |
| 地図切り替え | 合格 | 0 | `cff916ab0a8e1e91` |
| 戦略 | 合格 | 0 | `dcedb91280542acf` |
| 階段 | 15 | 0 | `13ab8986ad71cb77` |
| 効果 | 22 | 0 | `82ce807572a4cf71` |
| 地形の効果 | 16 | 0 | `e98d8714e5bed192` |
| 動き方 | 20 | 0 | `e451754a4e21329a` |

## 4. 画面で確かめる

1. 「戦略地図を作る」→「技を作る…」から「範囲技を追加」を選ぶ。
2. 発動回数を3にし、間隔を0.4秒にする。下見の印を右から左にも押して判定を比べる。
3. 人材に割り当て、通常戦闘で敵が円に入ったり出たりするときの命中を見る。

## 5. 決めたこと

- 連続発動は1回目の位置を固定し、発動間隔は開始からの時刻を毎回使う。設定できる間隔は0.10〜3.00秒で、回数を2回以上にしたときだけ編集できる。
- 下見は現在の戦闘ルールと同じ毎秒30刻みで判定を表示する。地点を明示的にクリックして狙う機能、飛び道具の一斉発射や貫通は別の作業。
- 開始時点は `bacb4a4`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-area-pulse-dec03`。

## 6. Windows用DLLの組み立て

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。

```text scons platform=windows target=template_release use_mingw=yes
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `<godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  <godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,<作業場所>\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

## 7. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_area-pulse.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/2026-12-03_reference-capability-inventory.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/area-pulse-battle.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_area_pulse.gd（許可：prototypes/09_strategy/tests/check_area_pulse.gd）
OK  prototypes/09_strategy/tests/check_area_pulse_editor.gd（許可：prototypes/09_strategy/tests/check_area_pulse_editor.gd）
OK  prototypes/09_strategy/tests/editor_area_pulse_battle_view.gd（許可：prototypes/09_strategy/tests/editor_area_pulse_battle_view.gd）
結果：OK 15 件、NG 0 件
```
