# #723 命中した相手の指定状態を解除する

技の「命中時のLua」で `remove_status("効果ID")` を呼べる。実際に命中した生存中の敵から、その状態の全段だけを解除する。対象に状態が付いていない場合は何も起きない。無効なID、本文のエラー、1命中での複数要求は既存の診断欄に表示し、その命中の要求を取り消す。[仕様 #723](https://github.com/ButaMonky/vahren-extension/issues/723)

## 作者が試す手順

1. 稽古作品 `data/strategy/b04_skill_sample/scenario.json` を開き、「データ」→「技を作る…」で「守りをほどく鈴」を選ぶ。
2. 「命中時のLua」を開く。「関数と効果ID」に付与と解除の書式がある。「試す」で、ダメージ1以上のとき `b04_guard` の解除が要求されることを確認する。
3. 技を使わせたい人材に割り当てる。通常戦闘では「息を整える」が付いた相手に命中すると、その守りが消える。試験は戦場の両者に守りを付けてから、スズの弾が飛んでいる間、敵への命中直後、途中保存から再開した戦闘を照合した。

![稽古作品の「守りをほどく鈴」。命中時Luaと解除関数の説明、下見の要求を表示](images/2026-12-04_issue-723-selective-dispel.png)

## 処理と互換性

- `skill_hit_lua.gd` が付与と解除を同じ1件の要求枠で扱い、`battle_sim.gd` が実命中の順に適用する。`apply_status` の既存の戻り値を保持した。制作窓に解除の書式と試行結果を追加した。
- `BattleNative.remove_effect(unit, def) -> bool` は対象の指定状態が消えた場合に真を返す。戦死者・固定物・範囲外の番号は対象外。状態を番号順に保持し、解除済みの補正だけが直ちに外れる。命中した刻みに新たに付いた別の効果は次の通常計算で初めて能力に反映する。周期ダメージ・回復・乱数を解除で再実行しない。
- 能力補正は効果IDごとに1回、周期ダメージは段数に比例する。既存効果を同じ刻みに二重にかけ直した例も照合した。実戦の二人の槍が同じ刻みに「鈍足の付与→守りの解除」の順に当たる試験では、鈍足の適用を早めず、守りだけが消える。
- 途中保存は既存の状態リストと能力補正をそのまま保存する。再開すると、次の命中Luaより先に通常の効果計算が通る。通常戦闘のこの呼び出し順と、付与・解除の前後からの再開を検証した。外部コードが生のネイティブ保存を復元し、最初の刻みより前に未反映の効果を直接変更する使い方は対象外。
- Windows release DLLを更新。解除機能を持たない旧バイナリでは、解除を要求したときに戦闘ライブラリが未対応と表示する。Linuxの共有ライブラリは所定の別ビルドで更新する。

## 確認

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 解除の対象・他の状態・同時命中・途中保存・作者下見、ヘッドレス | 32 | 0 |
| 同じ試験、Windows OpenGL互換 1920×1080、画面記録込み | 33 | 0 |
| 稽古作品・実命中 | 26 | 0 |
| 既存の命中Lua・追加の経路 | 39 + 24 | 0 |
| 周期Lua・周期Luaの条件付き状態 | 18 + 22 | 0 |
| 作者画面の範囲技・命中Luaヘルプ・稽古作品の再読込と出撃 | 8 + 11 + 28 | 0 |
| 比較値7本・変更範囲 | 7 + 13 | 0 |

変更前の専用試験は解除要求、ネイティブ関数、稽古見本で3件失敗した。最初の実装は「同じ刻みに付いた別の効果を1コマ早く反映」で失敗した。最終版では、その効果が通常の能力計算を通過したかを区別する。無効な要求、別対象、効果の残り時間・順、複数段、既存の付与と途中再開を検査した。

```powershell
& $godot --headless --path prototypes/09_strategy --script res://tests/check_remove_status.gd
& $godot --windowed --resolution 1920x1080 --rendering-method gl_compatibility --path prototypes/09_strategy --script res://tests/check_remove_status.gd
```

`VAHREN_REMOVE_STATUS_CAPTURE` にPNGの絶対保存先を指定すると描画の検査が1件加わる。

### 最終DLLの照合値

| 試験 | 照合値 |
|---|---|
| 同じ種の戦闘 | `cb28a9fe94cc8b20` |
| 地図切替 | `cff916ab0a8e1e91` |
| 戦略 | `dcedb91280542acf` |
| 登攀 | `13ab8986ad71cb77` |
| 効果 | `82ce807572a4cf71` |
| 地形と効果 | `e98d8714e5bed192` |
| 移動種別 | `e451754a4e21329a` |

`tools/run_tests.ps1` で上記7本を実行。所要100.22秒、終了コード0。詳細ログは `%TEMP%/vahren-723-final-seven`。

### Windows release の組み立て

MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。最終DLLのSHA-256は `0c8262d4a8f4c11428d0807a073cb84b5a93be6e9ae8978b3cb1930398a6d781`。

```text
scons platform=windows target=template_release use_mingw=yes
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_checkpoint.cpp ...
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-dec04-remove-status\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-dec04-remove-status\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-dec04-remove-status\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

## 作業記録

- 担当 Codex。作業枝 `codex/skill-lua-remove-status`、起点 `prototypes-02-09` の `0f6579adbcf9d66c763777df1df574ddf02df229`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-dec04-remove-status`。
- `05c42c3` 命中相手の指定状態を解除し、同じ刻みに付いた別の補正の適用順を守る。
- `0fefc66` 技の命中Luaから指定状態を解除し、稽古作品と途中再開で確かめる。
