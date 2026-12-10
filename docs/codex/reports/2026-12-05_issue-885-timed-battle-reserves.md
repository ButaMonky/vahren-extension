# 戦闘中に予備隊を登場させる

Issue #885。起点 6e25642d、枝 codex/timed-battle-reserves。作業場所 C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671。

1. 戦場の「区域・配置」で登場地点の区域を作る。
2. 「ギミック」で「予備隊を登場させる」を足し、出撃する人材のID・時刻・区域を指定する。発令は ◆ でも動かせる。台本のLua条件とも組み合わせられる。
3. 通常の戦闘に出撃すると、指定した部隊は時刻まで待機し、区域の中央から登場する。出現後はほかの部隊と同じ方法で命令できる。

初期の戦場に有効な登場指定があるとき、出撃編成内の該当部隊を予備隊にする。未到着の部隊は戦場・戦闘内の人数・勝敗判定に入らない。区域の中央がその兵種の足場でないと、その指定では出現しない。同じ部隊への複数の指定は最初の到着だけが有効。戦闘の途中セーブでは、登場済みの部隊と出撃枠の対応を保ち、予約を二重に実行しない。

時間切れでは登場済みの生存兵を通常の帰還に入れる。早期決着で登場しなかった攻め手は出撃元に留まり、行動済みにならない。未到着の守り手は勝利経験値を受けず、拠点を失った場合は既存の退却処理を使う。別拠点から戦略援軍を選ぶ経路は残る。

![北門から予備隊を登場させる設定](images/2026-12-05_issue-885-timed-battle-reserves.png)

## Windows の組み立て

MinGW-w64 16.2.0、SCons 4.11.1、godot-cpp 4.5（27d9dd2）。DLL SHA-256 は ba6fb6a56ef1cf75bd334e0ec093ac76e317e2ac5bc375c6d3ce4238823b44ae。従来のLinux用バイナリでは開始時の通常出撃になる。新しいネイティブ API を含むLinuxビルドは別途必要。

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
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-lua-author-reference-671\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-lua-author-reference-671\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-lua-author-reference-671\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

## Windows での確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 足場・一度だけ登場・登場前後の保存・時間切れと帰還・おまかせ・作者画面と実戦画面の選択 | 20 | 0 |
| 時間切れ | 45 | 0 |
| 戦闘の途中セーブ | 26 | 0 |
| 地図切替後の復元 | 19 | 0 |
| ギミックの部隊移動 | 16 | 0 |

照合値7本はすべて一致。

```text
check_determinism  成功 合格  失敗 0  cb28a9fe94cc8b20
check_switch  成功 合格  失敗 0  cff916ab0a8e1e91
check_strategy  成功 合格  失敗 0  dcedb91280542acf
check_climb  成功 15  失敗 0  13ab8986ad71cb77
check_effects  成功 22  失敗 0  82ce807572a4cf71
check_terrain_effects  成功 16  失敗 0  e98d8714e5bed192
check_move_types  成功 20  失敗 0  e451754a4e21329a
```

範囲検査 NG 0。
