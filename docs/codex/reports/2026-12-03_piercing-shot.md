# 貫通弾の制作と通常戦闘

## 1. まとめ

技エディターで「貫通弾」を作り、射程、弾速、総飛距離、命中する上限を設定できる。下見では固定した向きに進む弾と命中順を確認できる。通常戦闘では、その刻みに弾が通った区間と敵の体が触れた順に命中し、同時に触れた敵はユニット番号順で処理する。1発の弾が同じユニットに命中するのは1回まで。

![水路の街で進む貫通弾](images/piercing-shot-battle.png)

| 項目 | 結果 |
| --- | --- |
| 制作 | 射程と総飛距離を別々に表示。命中上限1〜32、既定3。設定を保存して再読込できる |
| 判定 | 刻みの間で体を通り抜ける高速弾、体の縁、飛距離の終点、同時命中を確認 |
| 対象 | 味方・倒れた敵・選択対象外の建物を通過。敵の破壊可能な建物には設定に応じて当たる |
| 発射後 | 発射者・狙った敵が倒れても直進し、戦闘の終了・地図変更で消える |
| 従来の戦闘 | 照合値7本が一致。追尾弾と連続範囲技の試験も通過 |

## 2. 変更したファイル

- `combat_skill.gd`、`strategy/combat_skill_editor.gd` に貫通弾の保存・編集・下見を追加。
- `battle_view.gd` の戦闘表示は `get_piercing_shots()` から座標と方向を受け取り、進む向きに沿って弾を描く。
- `native/core/battle_core.cpp`、`battle_core.h`、`native/godot/battle_native.cpp`、`battle_native.h` に接触の計算・順序・命中履歴・描画用の通知を追加。WindowsのDLLを更新。
- `check_piercing_shot.gd`、`check_piercing_skill_editor.gd`、`editor_piercing_battle_view.gd` で計算・制作・通常戦闘を確認。

## 3. 試験と計測

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 貫通弾の計算 | 13 | 0 | |
| 貫通弾の制作 | 13 | 0 | |
| 貫通弾の通常戦闘表示（1920×1080で起動） | 6 | 0 | |
| 追尾弾の計算 | 18 | 0 | |
| 追尾弾の制作 | 15 | 0 | |
| 連続範囲技の計算 | 12 | 0 | |
| 決定性 | 合格 | 0 | `cb28a9fe94cc8b20` |
| 地図切り替え | 合格 | 0 | `cff916ab0a8e1e91` |
| 戦略 | 合格 | 0 | `dcedb91280542acf` |
| 階段 | 15 | 0 | `13ab8986ad71cb77` |
| 効果 | 22 | 0 | `82ce807572a4cf71` |
| 地形の効果 | 16 | 0 | `e98d8714e5bed192` |
| 動き方 | 20 | 0 | `e451754a4e21329a` |

組み立て前のDLLで実戦試験は、貫通弾の計算を使えない項目で失敗した。組み立て後の一括試験では、計算試験が発射前に待ち時間を打ち切っていた。試験側で初回の攻撃間隔10秒を待てるようにした。命中数や期待時刻は変えず、その試験だけ再実行し13件通過した。

計算だけのMinGW単体計測。512×512、1,024体、最初の120刻みを除いて360刻みを計測した。

| 条件 | 中央値 | 95パーセンタイル |
| --- | ---: | ---: |
| 通常戦闘 | 0.378 ms | 0.738 ms |
| 貫通弾あり（同時に最大1,536発） | 0.516 ms | 1.560 ms |

## 4. 画面で確かめる

1. 戦略画面の「技を作る…」で貫通弾を足し、総飛距離と上限を変更する。
2. 下見の再生位置を前後に動かし、弾が届く距離と複数の標的に当たる順を比べる。
3. 人材に割り当て、通常戦闘で同じ向きに進む弾を見る。

## 5. 決めたこと

- 通常の遠距離攻撃と同じく、地形の段差や通行不可マスでは弾を止めない。遮蔽物で止まる弾は別に扱う。
- 画面の下見には説明用の静止した標的を使い、実戦ではその刻みの敵の位置で判定する。
- 開始時点は `315c6cb`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-piercing-shot-dec03`。

## 6. Windows用DLLの組み立て

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。

```text
scons platform=windows target=template_release use_mingw=yes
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
OK  docs/codex/reports/2026-12-03_piercing-shot.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/piercing-shot-battle.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_piercing_shot.gd（許可：prototypes/09_strategy/tests/check_piercing_shot.gd）
OK  prototypes/09_strategy/tests/check_piercing_skill_editor.gd（許可：prototypes/09_strategy/tests/check_piercing_skill_editor.gd）
OK  prototypes/09_strategy/tests/editor_piercing_battle_view.gd（許可：prototypes/09_strategy/tests/editor_piercing_battle_view.gd）
結果：OK 13 件、NG 0 件
```
