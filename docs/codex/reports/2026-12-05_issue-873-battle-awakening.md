# 会話のあとで指定人材を同じ部隊のまま変身させる

Issue #873、起点 `9c6defcba3f7d283d88031202d4599f083f33055`、枝 `codex/battle-awakening`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`。

## まとめ

ギミックの「戦略演出」で「演出中は戦闘を止める」をオンにし、「演出のあとに人材を変身させる」に人材ID・兵種ID・任意の技IDを指定する。たとえば発生条件を `return battle_person_state('mio') == 'defeated'` にして、人材 `suzu`、兵種 `b04_marking`、技 `b04_mark` を設定する。台本が終わるとスズがその場で弓兵になり、固有技「水の印」を使う。変身中の戦闘を保存して再開でき、おまかせ戦闘も演出時間を挟まず同じ戦闘刻みで変身する。

- 人材ID、部隊、陣営、位置、向き、体力の割合を維持。元の姿で準備中だった攻撃や発射済みの弾・設置技は終了する。掛かっている状態と既存の召喚兵は維持する。
- 効果はその戦闘中。戦闘結果は元の人材IDに集計する。変身先で現在位置に立てない場合や、同じ人材を複数配置した試験戦闘では変身を実行しない。
- 試験時の位置比較は、台本が始まって戦闘を止めた瞬間と変身直後を比べた。出撃直後の位置では、その間の通常の移動まで含まれていたため、比較の起点を修正した。

![作者が指定した兵種へ変身し、元の陣営と位置のまま戦闘に戻ったスズ](images/2026-12-05_issue-873-battle-awakening.png)

## 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 変身、体力の割合、同じ部隊、変身後のセーブと攻撃 | 9 | 0 |
| 作者画面から出撃、会話、変身、新しい技の命中、帰還集計・1920×1080 | 15 | 0 |
| 同じ経路・ヘッドレス | 14 | 0 |
| 戦闘の途中復元 | 26 | 0 |
| 台本の発生条件 | 11 | 0 |
| 変更前DLLの戦闘セーブを復元し、12刻み後まで照合 | 1 | 0 |

「水の印」が敵に実際に命中し、作品の固有効果を付けた。変身後に勝敗を付け、元の人材IDで生存していることを戦闘結果に集計した。変更前のDLLが出した戦闘セーブからの照合値は24刻みで `013c4364d737da8f`。全試験の一括実行は行っていない。

| 照合試験 | 値 | 結果 |
| --- | --- | --- |
| determinism | `cb28a9fe94cc8b20` | 一致 |
| switch | `cff916ab0a8e1e91` | 一致 |
| strategy | `dcedb91280542acf` | 一致 |
| climb | `13ab8986ad71cb77` | 一致 |
| effects | `82ce807572a4cf71` | 一致 |
| terrain_effects | `e98d8714e5bed192` | 一致 |
| move_types | `e451754a4e21329a` | 一致 |

## Windows DLL

MinGW-w64 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。Windows DLLのSHA-256は `f3d95b4438f2523c94fa8025154de84d0393c9c1a7745c10e205e4157cf6059c`。以前の点検で開いたままのGodotがDLLを使用中だったため、対象プロセスを閉じ、組み立て済みのgodot-cppを再利用してリンクを完了した。Linux用バイナリは更新していない。

```text
scons platform=windows target=template_release use_mingw=yes
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-lua-author-reference-671\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-lua-author-reference-671\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-lua-author-reference-671\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

## 範囲検査

```text
OK  docs/codex/reports/2026-12-05_issue-873-battle-awakening.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-05_issue-873-battle-awakening.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_cutscene.gd（許可：prototypes/09_strategy/scripts/battle_cutscene.gd）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/data_loader.gd（許可：prototypes/09_strategy/scripts/data_loader.gd）
OK  prototypes/09_strategy/scripts/editor/tool_gimmick.gd（許可：prototypes/09_strategy/scripts/editor/tool_gimmick.gd）
OK  prototypes/09_strategy/scripts/gimmick_view.gd（許可：prototypes/09_strategy/scripts/gimmick_view.gd）
OK  prototypes/09_strategy/scripts/main.gd（許可：prototypes/09_strategy/scripts/main.gd）
OK  prototypes/09_strategy/scripts/rig_battle_view.gd（許可：prototypes/09_strategy/scripts/rig_battle_view.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_battle.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_battle.gd）
OK  prototypes/09_strategy/tests/check_battle_awakening_scene.gd（許可：prototypes/09_strategy/tests/check_battle_awakening_scene.gd）
OK  prototypes/09_strategy/tests/check_native_person_transform.gd（許可：prototypes/09_strategy/tests/check_native_person_transform.gd）
結果：OK 18 件、NG 0 件
```
