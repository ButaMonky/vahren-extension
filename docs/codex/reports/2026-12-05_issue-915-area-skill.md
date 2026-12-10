# 戦闘の台本で区域の中央を狙って技を使う

## 1. まとめ

ギミックの「区域を狙って技を使う」で、術者、発技時刻、地図で名前を付けた区域を指定できる。設定中は区域と中心を真上・斜めの両方に表示する。設置技と範囲技は中心に効果を置き、光線・貫通弾・反射弾は中心へ向けて発射する。

![真上と斜めで狙う区域と中央を表示](images/2026-12-05_issue-915-area-skill.png)

## 2. 実装と確認

| 項目 | 結果 |
| --- | --- |
| 編集・保存 | 1920×1080の2画面で術者、時刻、区域を入力。実際に保存した地図と台本を読み直し、指定区域の中央に設置した。 |
| 発技・着弾 | 敵が立っていない中央に設置・範囲技を置ける。光線は照準の軸上の敵に命中し、脇の囮は無傷。貫通弾と反射弾も同じ照準を使う。 |
| Lua | 区域を狙うと `has_target()` は false、`target_hp()` と `target_max_hp()` は nil。人材を狙うと従来の体力の数値を返す。偽を返した場合は区域にも発技しない。 |
| 再開 | 地面に置いた効果と貫通弾の溜めから、それぞれ保存を開き直した。元の区域を狙うまま戦闘が進み、再開後の照合値が一致した。 |
| 互換 | 地点を狙う連射の溜め・連射・硬直を含むときだけネイティブ保存は版14。その他は機能ごとに従来の版を使う。 |

戦闘の `queue_person_skill_at(caster, point)` は次の刻みの地点指定を受け取る。追尾・連鎖や回復など人材が必要な技は、人材を指定する元のトラックから使える。今回の区域トラックは術者に割り当て済みの技を使用する。その場で別の技を選ぶ機能は [#915](https://github.com/ButaMonky/vahren-extension/issues/915) の残り。Windowsで確認し、Linuxバイナリは更新していない。

## 3. 手で確認する

地図の区域に名前を付け、ギミックに「区域を狙って技を使う」を追加する。術者と時刻、狙う区域を設定し、真上と斜めを並べて中心を確認する。術者に設置技などを割り当て、地図を保存してから試験戦闘を始める。

## 4. 組み立てと起点

MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。作業場所 `%TEMP%/vahren-vt-coverage-followup`、起点 `d194edd7`、枝 `codex/gimmick-area-skill`。

```text
scons platform=windows target=template_release use_mingw=yes
```

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_core.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

## 5. 試験結果

変更前の試験では、空の区域への設置、区域への連射、連射の照準維持を含む5件が失敗。対応後は以下の通り。

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| ギミックの部隊命令（1920×1080・2画面） | 65 | 0 | |
| ギミックの部隊命令（画面なし） | 52 | 0 | |
| 技の発動条件Lua | 22 | 0 | |
| 技の命中Lua | 50 | 0 | |
| 弾の連射 | 18 | 0 | |
| 時間切れ | 45 | 0 | |
| 旧Windows DLLが出した版13の再開 | 1 | 0 | f7f3ac2abba8984b |
| check_determinism | 合格 | 0 | cb28a9fe94cc8b20 |
| check_switch | 合格 | 0 | cff916ab0a8e1e91 |
| check_strategy | 合格 | 0 | dcedb91280542acf |
| check_climb | 15 | 0 | 13ab8986ad71cb77 |
| check_effects | 22 | 0 | 82ce807572a4cf71 |
| check_terrain_effects | 16 | 0 | e98d8714e5bed192 |
| check_move_types | 20 | 0 | e451754a4e21329a |

照合値7本一致。範囲検査 OK 15、NG 0。
