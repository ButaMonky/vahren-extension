# #1495 原作式の技 段階4：動きの型と大きさの変化

仕様書：docs/codex/tasks/CLASSIC-SKILL.md §2.3（この PR で足した）・§3（段階4）。ブランチ `claude/classic-skill-4`（PR #1673 の `claude/classic-skill-3` の上）。

## 作ったもの
- `native/core/classic_core.*`：動きの型（まっすぐ・drop・throw・arc・circle・swing）、homing2、大きさ・速さ・不透明度の変化（resize_w・h・a・s と start・min・max・interval・reverse）。落ちる型は空中で当たらず、落ちたコマに当たる。
- `native/core/battle_checkpoint.cpp`：途中保存を版35に。弾の新しい欄（今の速さ・不透明度・高さ・出た所・落ちる所・角度・半径・向き・落ちたコマ・向きが合ったか）と、Lua の部品の新しい欄（段階3の allfunc・random_space_min も）を書く。原作式の技の戦闘は版35で保存する。
- `native/godot/battle_native.*`：新しい欄を受け取る。`get_classic_shot_looks()`（弾1つに [高さ, 不透明度, 動きの型, drop の傾き]、`get_classic_shots` と同じ順）。
- `scripts/classic_skill.gd`：movetype を番号にし、段階4の数の欄を C++ へ渡す。欄の表に circle_radius・circle_spin・throw_max・resize_*_start/min/max を足し、説明を書いた。`WORKING_STAGE` を 4 に。
- 分けたもの：見た目の描き方（anime・bright・color・rotate・alpha_tip/butt・flash・shake・ground、高さを使った描き方）は #1689（Claude Duet でよい）。撃ち手の動き（slide・forward・follow）と相殺（collision）は #1690。これらの欄はエディターの説明に「まだ戦闘では効かない」と書いた。

## 仮に決めたこと（公開の作り方の説明が元。解析では確かめていない）
- 式の形（throw は放物線、arc は半円、circle は円の上を speed px、swing は speed 度）。仕様書 §2.3。
- 落ちる型の当たりは「落ちたコマに1回、hard≠0 なら落ちてから hard コマごと」。
- swing の当たりの四角は回さない（今の当たりの仕組みのまま）。start_degree_type（向きで符号を変える）はまだ無い。
- drop で上がる型は最初から地面にあるものとして当たる。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| C++ `classic_shot_test`（段階4 を 22 件追加） | 失敗 0 |
| C++ `classic_battle_test`（保存の版の期待を 35 に） | 失敗 0 |
| C++ 単体試験の残り5本 | すべて失敗 0 |
| `tests/check_classic_motion.gd`（新規） | 13 成功・0 失敗 |
| 原作式の技の試験（heal 7、lua 62、missile 20、skill 151、editor 7、editor_tree 55） | すべて失敗 0 |
| check_strategy の照合値 | `9d4e0516a15f36f1`（本線と同じ） |
| 途中保存・巻き戻し（checkpoint 26、rewind 101、rewind_lua 88、after_switch 19、flood 16、objects 16） | すべて失敗 0 |
| 弾・回復・新方式（ally_heal 11、ally_buff 31、homing 18、piercing 13、piercing_rehit 12、chain 15、area_burst 20、vt_damage 41、vt_mp 25、vt_action_speed 22、vt_stat_names 37、battle_hooks 110、b04 26、skill_seal 45、combat_skill_editor 10、homing_skill_editor 15） | すべて失敗 0 |

- 既存の試験の期待を変えた所：`check_classic_missile` の「段階2で効かない欄（resize_w）は渡さない」→「段階4の欄は渡す」、`check_classic_lua` と `classic_battle_test` の途中保存の版 34・33 → 35。どちらもこの PR で欄と版を足したための変更。

## 組み立て
- Windows 用 DLL：`%LOCALAPPDATA%\CodexCpp\build-classic` で `scons platform=windows target=template_release use_mingw=yes -j8`（godot-cpp 4.5、WinLibs MinGW）。
- Linux 用 .so はこの PC では作れない。作れる側（Claude Duet）にお願いしたい。
