# #1113 連射の溜め・発射・硬直の移動と下見

## まとめ

「技を作る」で、飛び道具の基本移動率に加えて溜めと硬直の移動率を個別に指定できる。0%は停止。個別設定を外すと、従来の基本移動率を全段階で使う。初弾の踏み込み・反動を組み合わせられる。下見では「平地」「斜面」「通れない段差」を選べ、試験地形は作品に保存しない。

| 項目 | 結果 |
| --- | --- |
| 溜め・発射・硬直 | 例として通常速度の50%／100%／0%を作者画面で指定・保存・再読込。連射中に移動命令へ従い、最終弾の刻みから硬直率を適用する。 |
| 初弾・障害物 | 同じ初弾の設定で、低い斜面は越え、通れない段差と壁は踏み込み・反動を止めた。弾は動く前の位置から出る。 |
| 中断・対象消失 | 最初の弾は飛行を続け、予約済みの後続弾が止まる。硬直率0%で中断の刻みから止まる。使用者の固定時も後続弾を止める。 |
| 下見・通常戦闘 | 平地・斜面・崖で、発射前後と硬直中の使用者の位置を同じ地図座標で比較した。対象が倒れる場合も作者の下見で確認。 |
| 途中保存・既存技 | 個別移動率が付いた編成だけ内部版27で保存。第21版の従来設定は旧DLLの5579バイトとSHA-256一致。新設定の保存は異なる移動率を持つ編成で拒否し、同じ編成で続行と一致。槍の固定終点の試験28件が成功。 |

![溜め50%、発射100%、硬直0%で崖の前から発射する下見](images/issue-1113-volley-phases.png)

斜め画面の高い崖では、崖上 (20.5, 23.5) のクリックが (17.5, 20.5) と逆算される既存の問題を再現した。平地・斜面では通常の画面入力、崖では比較先と同じ地図座標を戦闘の移動命令に渡した。クリックの修正は #1143 で追う。

## 手で確かめる

1. 戦略地図の「技を作る…」で貫通弾を追加し、「溜め・連射・硬直を設定する」をオンにする。
2. 「発技中の移動速度」を100%にし、「溜め・硬直の移動率を分ける」で溜め50%・硬直0%を指定する。「初弾の踏み込み・反動」を1マスにする。
3. 下見の地形を選び、再生位置を発射の前後へ移す。「下見の対象」を「倒れる」にして、残りの発射と硬直を確かめる。
4. 人材に技を割り当てて保存。通常出撃で移動を指示し、射手の移動と発射を確かめる。

## 試験

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 作者画面・通常戦闘、1920×1080 | 35 | 0 |
| ネイティブの段階別移動と保存 | 25 | 0 |
| 既存の移動／初弾／槍／扇と散布の試験 | 13／18／28／94 | 0 |

変更前のDLLでは段階別の試験が16件成功・9件失敗。修正後の確認には入力の検証、段階の移動量、途中保存の形式と条件、対象消失時の硬直を含む。新形式の途中保存は戦闘エンジンの保存と復元で比較した。範囲検査はOK 12件・NG 0件。

| 照合 | 結果 |
| --- | --- |
| check_determinism | `cb28a9fe94cc8b20` |
| check_switch | `cff916ab0a8e1e91` |
| check_strategy | `1b723762c6ff281a` |
| check_climb | `13ab8986ad71cb77` |
| check_effects | `82ce807572a4cf71` |
| check_terrain_effects | `e98d8714e5bed192` |
| check_move_types | `e451754a4e21329a` |

## 変更と組み立て

- 技の検査・作者画面・連射プレビューと、C++の移動率・連射の途中保存、Windows DLLを更新。地図形式は変更なし。Linux用同梱ライブラリの再ビルドと点検は #475 の対象。
- `CombatSkill.volley_can_move(data)` はいずれかの段階で歩けるとき true を返す。歩行命令を出す下見を選ぶために使用。初弾の踏み込みは独立。
- 動作は連射対応の飛び道具に適用。連射開始の刻みは従来どおり。硬直があるときは最終弾または中断した刻みから硬直率が効く。

起点 `7c0ecaa23bd0ab826a92ee4afaa363ceea28e35b`。枝 `codex/skill-cast-movement`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-vt-author-audit-dec05`。

MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp `27d9dd2`。実行 `scons platform=windows target=template_release use_mingw=yes`。

```text
scons: done reading SConscript files.
scons: Building targets ...
scons: godot-cpp の windows.template_release.x86_64.a is up to date.
Compiling shared core\battle_checkpoint.cpp ...
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
Linking Shared Library prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

```scope
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/native/core/battle_checkpoint.cpp
allow: prototypes/09_strategy/native/core/battle_core.cpp
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/scripts/combat_skill.gd
allow: prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd
allow: prototypes/09_strategy/scripts/strategy/projectile_volley_preview.gd
allow: prototypes/09_strategy/tests/check_projectile_volley_phases.gd
allow: prototypes/09_strategy/tests/editor_projectile_volley_phases.gd
```
