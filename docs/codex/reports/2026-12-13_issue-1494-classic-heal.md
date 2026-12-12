# #1494 原作式の技 段階3：回復

仕様書：docs/codex/tasks/CLASSIC-SKILL.md §2.1・§3（段階3）。解析資料 REF_SIMPLE_BATTLE_ENGINE §5.1・§16.2 に合わせた。ブランチ `claude/classic-skill-3`。

## 作ったもの
- `native/core/battle_core.*`：入口の部品が `func: heal` の兵種は敵を狙わず、味方の回復の段階（resolve_ally_heals）で `resolve_classic_heal` を使う。
  - 隣に敵がいて `range_min` ≠ 0 なら使わない（解析 §5.1）。
  - 距離（中心どうし、px）が `range` 以内の傷ついた味方に効く。`allfunc` なら全員（`random_space_min` より近い人は除く。解析 §16.2）、そうでなければ一番多く体力を失った1人。
  - 量は威力の元 × pct（守りは引かない）。最大体力で止まる。回復の出来事（EV_HEAL）を出す。
  - 回復した人ごとに、その人の所から次の部品を出す（光などの演出）。
- `native/core/classic_core.*`：弾を出さずに効いた部品の「次の部品」だけを出す `ClassicRunner::follow`。部品の欄 `allfunc`・`random_space_min`。
- `native/godot/battle_native.cpp`：`allfunc`・`random_space_min` を受け取る。
- `scripts/classic_skill.gd`：`allfunc`・`random_space_min` を C++ へ渡す。戦闘で効く段階 `WORKING_STAGE` を 3 に（エディターの「回復」のまとまりが効く欄になる）。
- `scripts/battle_view.gd`：原作式の技がある戦闘でも回復の絵を出す。

## 仮に決めたこと（解析で確かめきれていない）
- 1人を選ぶ決まり：一番多く体力を失った人、同じなら近い人、さらに同じなら番号の小さい人（Ex の今の回復と同じ）。原作の候補の並べ替え（0x54A5F0 など）は未解読。
- 量に乱数を掛けない（Ex の新方式の回復と同じ）。原作の `Damage_ComputeSkillStrength` の乱数は未確認。
- `allfunc` で1人でも効いたときに原作が自分にも処理を呼ぶ点は、演出か回復かが未確認のため入れていない（自分が範囲にいて傷ついていれば、他の人と同じく効く）。
- 「隣に敵がいる」は、戦闘の当たりの円どうしの隙間が 0.5 マス以内。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| C++ `core_tests/classic_battle_test.cpp`（回復 9 件を追加） | 失敗 0 |
| C++ 単体試験の残り6本 | すべて失敗 0 |
| `tests/check_classic_heal.gd`（新規） | 7 成功・0 失敗 |
| 原作式の技の試験（check_classic_lua 62、check_classic_missile 20、check_classic_skill 136、editor_classic_skill 7、editor_classic_skill_tree 55） | すべて失敗 0 |
| check_strategy の照合値 | `9d4e0516a15f36f1`（本線と同じ） |
| 途中保存・巻き戻し（checkpoint 26、rewind 101、rewind_lua 88、after_switch 19） | すべて失敗 0 |
| 回復・弾・新方式（ally_heal 11、ally_buff 31、homing 18、piercing 13、vt_damage 41、vt_mp 25、vt_action_speed 22、vt_stat_names 37、battle_hooks 110、b04 26、skill_seal 45、combat_skill_editor 10） | すべて失敗 0 |

## 組み立て
- Windows 用 DLL：`scons platform=windows target=template_release use_mingw=yes -j8`（MinGW-w64 WinLibs UCRT、SCons 4.11.1、godot-cpp 4.5）。日本語のフォルダーでは最後に失敗するので、`%LOCALAPPDATA%\CodexCpp\build-classic` に native を写して組み立てた。SConstruct は変えていない。
- Linux 用 .so はこの PC では作れない。作れる側（Claude Duet）で組み直しをお願いしたい。
