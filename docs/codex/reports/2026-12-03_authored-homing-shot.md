# 戦略エディターで追尾弾を作る

## 1. まとめ

「技を作る…」に追尾弾を追加した。射程、弾の速さ、飛べる総距離を設定して、人材に割り当てられる。戦闘では発射時にダメージを出さず、弾が相手の現在位置を追い、当たりの半径に入った刻みにダメージを出す。

| 項目 | 結果 |
| --- | --- |
| 技の追加・名前・数値・下見 | 射程、速度、総飛距離を別々に設定。静止した相手を例に、毎秒30刻みで弾の位置・命中・消失を下見する |
| 保存・再読込・人材への割り当て | シナリオに保存し、出撃した人材本人の攻撃に反映 |
| 実戦での飛行と命中 | 相手が移動すると弾の向きを変更。飛距離の上限までに届かなければ消失 |
| 弾の後片付け | 対象が倒れる、戦闘中に地図が切り替わる、戦闘が終わる場合に消失 |

## 2. 決めたこと

- 一度発射した弾は発射順に更新し、対象が倒れた場合は消す。味方や別の敵に対象を切り替えない。
- 発射の判定と攻撃間隔、命中時の守備・高低差・ダメージ計算は兵種の既存ルールを使う。発射済みの弾は、戦闘が続く間は発射した人材が倒れても飛ぶ。
- 射程は発射できる範囲。総飛距離は、曲がった分も足した弾がたどれる距離。
- 今回の弾は地形や壁との衝突を計算せず、地面から少し浮かせて描く。飛行中の座標は戦闘の計算側に持ち、表示側が読み取る。
- Linux 用の組み立てと表示を確認していない。追尾弾に対応する戦闘ライブラリが入るまでは、制作画面に試せない旨を出し、その環境の戦闘は兵種の攻撃を使用する。

## 3. 変更したファイルと読み取り口

| 場所 | 変更 |
| --- | --- |
| `native/core/battle_core.cpp`・同 `.h` | 弾の発射、移動、命中、消失 |
| `native/godot/battle_native.cpp`・同 `.h` | `get_homing_shots()` が飛行中の弾の地図座標を返す |
| `native/godot/sprite_batch.cpp`・`scripts/battle_view.gd` | 飛行中の光点、命中した相手の発光 |
| `scripts/combat_skill.gd`・`scripts/strategy/combat_skill_editor.gd`・`scripts/battle_sim.gd` | 追尾弾の初期値、保存内容の検査、制作画面、出撃時の割り当て |
| `tests/check_homing_shot.gd`・`tests/check_homing_skill_editor.gd` | 計算と制作から出撃までの試験 |
| `bin/libbattle.windows.x86_64.dll` | Windows 用の組み立て結果 |

## 4. 確かめ方

1. 戦略マップエディターでシナリオを開き、「技を作る…」から「追尾弾を追加」を押す。
2. 射程、速度、総飛距離を調整する。横棒を動かして、弾が命中する場合と飛距離が足りない場合を比べる。
3. 人材を選んで割り当て、シナリオを保存して開き直す。
4. その人材を出撃させ、青白い光点が敵に届いてから命中することを確認する。

## 5. 試験結果

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| `check_homing_shot` | 18 | 0 |  |
| `check_homing_skill_editor`（画面なし・画面ありで各1回） | 各15 | 0 |  |
| `check_fixed_strike` | 11 | 0 |  |
| `check_combat_skill_editor` | 10 | 0 |  |
| `check_determinism` | 合格 | 0 | `cb28a9fe94cc8b20` |
| `check_switch` | 合格 | 0 | `cff916ab0a8e1e91` |
| `check_strategy` | 合格 | 0 | `dcedb91280542acf` |
| `check_climb` | 15 | 0 | `13ab8986ad71cb77` |
| `check_effects` | 22 | 0 | `82ce807572a4cf71` |
| `check_terrain_effects` | 16 | 0 | `e98d8714e5bed192` |
| `check_move_types` | 20 | 0 | `e451754a4e21329a` |

統合試験の初回は確認項目15件が通ったが、画面なしの終了時にループ音の再生とWAVが各1件残った。試験側で編集画面から戦闘へ通常どおり切り替え、試験終了前に音声を止めてから画面を破棄するように修正した。修正後は該当する試験だけを再実行し、画面なし・ありともエラーや残留なし。

C++の計算だけを直接起動した独立の確認では、移動する相手を追う場合の照合値 `77e57304f24d8350` が同じ種の2回で一致した。

![追尾弾の射程・速さ・総飛距離と下見](images/authored-homing-editor.png)

![水路と時計塔の街で敵へ向かう青白い弾](images/authored-homing-battle.png)

## 6. 作業情報

- 元のコミット `71eb934`
- 作業ブランチ `codex/authored-homing-shot`
- 作業場所 `%TEMP%/vahren-authoring-roundtrip-dec03`
- C++ は MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）を使用した。

`	ext
scons platform=windows target=template_release use_mingw=yes
Compiling <godot-cpp>\gen\src\classes\script_editor.cpp ...
Compiling <godot-cpp>\gen\src\classes\stream_peer.cpp ...
Compiling <godot-cpp>\gen\src\classes\rd_pipeline_specialization_constant.cpp ...
Compiling <godot-cpp>\gen\src\classes\visual_shader_node_determinant.cpp ...
Compiling shared core\battle_core.cpp ...
Compiling shared core\layer_core.cpp ...
Compiling shared core\paint_core.cpp ...
Compiling shared core\terrain_mesh.cpp ...
Compiling shared core\ma_impl.c ...
Compiling shared godot\audio_native.cpp ...
Compiling shared godot\auto_placement_native.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\layer_native.cpp ...
Compiling shared godot\paint_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
Compiling shared godot\terrain_native.cpp ...
Linking Static Library <godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  <godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,<作業場所>\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
``n
## 7. 変更範囲と実装コミット

範囲検査 OK 15 件、NG 0 件。

```text
7fed3e2 追尾弾を制作して通常の戦闘で使えるようにする
```
