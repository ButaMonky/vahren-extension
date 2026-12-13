# #1690 原作式の技 段階4c：撃ち手の動きと相殺

仕様書：docs/codex/tasks/CLASSIC-SKILL.md §2.4（この PR で足した）。ブランチ `claude/classic-skill-4c`（PR #1694 の `claude/classic-skill-4` の上）。

## 作ったもの
- `native/core/classic_core.*`：follow（rush の後の弾が先頭の後ろに並ぶ）、相殺（offset・hard2・collision）。相殺された弾は collision の部品を出す。
- `native/core/battle_core.*`：slide（撃ち手が滑る。slide_speed・slide_delay・slide_stamp）、forward（使いながら近づく）、collision の部品のつなぎ（一覧の番号 6）。
- `native/core/battle_checkpoint.cpp`：途中保存を版36に（滑っている途中、follow の先頭、部品の新しい欄）。
- `native/godot/battle_native.cpp`：新しい欄を受け取る。Lua の部品でも collision をつなげる。
- `scripts/classic_skill.gd`：offset（一覧・on）・offset_attr を印の番号に、hard2 の on、follow の数、slide_stamp を C++ の形に。`NEXT_LISTS` に collision。欄の表の offset・hard2・far の説明を原作の意味に直した（前は誤っていた）。slide_delay・slide_stamp・offset_attr を足した。
- Lua の `shot{...}` には collision のつなぎはまだ足していない（足すと Lua の命令の数の上限に、64 個の部品の組が届かなくなるため。必要なら別に相談）。「Lua で書くと」では collision の所に、まだ書けないという1行を出す。

## 仮に決めたこと
- 相殺は両方消える。hard2 が強い方だけ残る。相殺の当たりは弾どうしの四角の重なり。
- slide は Ex の1刻みごとに「速さ × 1刻みのコマ数」進む。行けない所では止まり、留まらない型は戻る。
- forward は「射程の中でも、触れるまで目標へ歩く」。
- far（近いと使わない）は説明だけ直し、動きはまだ入れていない。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| C++ `classic_shot_test`（follow・相殺 4 件を追加） | 失敗 0 |
| C++ `classic_battle_test`（slide・forward・版36 を追加） | 失敗 0 |
| C++ 単体試験の残り5本 | すべて失敗 0 |
| `tests/check_classic_cancel.gd`（新規） | 12 成功・0 失敗 |
| 原作式の技の試験（heal 7、lua 62、missile 20、motion 13、skill 154、editor 7、editor_tree 55） | すべて失敗 0 |
| check_strategy の照合値 | `9d4e0516a15f36f1`（本線と同じ） |
| 途中保存・巻き戻し（checkpoint 26、rewind 101、rewind_lua 88、after_switch 19、flood 16、objects 16） | すべて失敗 0 |
| 弾・回復・新方式（ally_heal 11、ally_buff 31、homing 18、piercing 13、piercing_rehit 12、chain 15、area_burst 20、vt_damage 41、vt_mp 25、vt_action_speed 22、vt_stat_names 37、battle_hooks 110、b04 26、skill_seal 45、combat_skill_editor 10、homing_skill_editor 15） | すべて失敗 0 |

- 既存の試験の期待を変えた所：途中保存の版 35 → 36（`check_classic_lua`・`check_classic_motion`・`classic_battle_test`）、`check_classic_motion` の「slide は渡さない」→「見た目だけの欄は渡さない」（slide が効くようになったため）。

## 組み立て
- Windows 用 DLL：`%LOCALAPPDATA%\CodexCpp\build-classic` で組み立てた。Linux 用 .so はこの PC では作れない。
