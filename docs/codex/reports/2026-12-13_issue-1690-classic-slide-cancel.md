# #1690 原作式の技 段階4c：撃ち手の動きと相殺

仕様書：docs/codex/tasks/CLASSIC-SKILL.md §2.4（この PR で足した）。ブランチ `claude/classic-skill-4c`（PR #1694 の `claude/classic-skill-4` の上）。

## 作ったもの
- `native/core/classic_core.*`：follow（rush の後の弾が先頭の後ろに並ぶ）、相殺（offset・hard2・collision）。相殺された弾は collision の部品を出す。
- `native/core/battle_core.*`：slide（撃ち手が滑る。slide_speed・slide_delay・slide_stamp）、forward（使いながら近づく）、collision の部品のつなぎ（一覧の番号 6）。
- `native/core/battle_checkpoint.cpp`：途中保存を版36に（滑っている途中、follow の先頭、部品の新しい欄）。
- `native/godot/battle_native.cpp`：新しい欄を受け取る。Lua の部品でも collision をつなげる。
- `scripts/classic_skill.gd`：offset（一覧・on）・offset_attr を印の番号に、hard2 の on、follow の数、slide_stamp を C++ の形に。`NEXT_LISTS` に collision。欄の表の offset・hard2・far の説明を原作の意味に直した（前は誤っていた）。slide_delay・slide_stamp・offset_attr を足した。
- `scripts/skill_hit_lua.gd`：Lua の `shot{...}` の部品に `:collision{...}` を足せるようにした。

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
| 回帰 | 後で記入 |

- 既存の試験の期待を変えた所：途中保存の版 35 → 36（`check_classic_lua`・`check_classic_motion`・`classic_battle_test`）。

## 組み立て
- Windows 用 DLL：`%LOCALAPPDATA%\CodexCpp\build-classic` で組み立てた。Linux 用 .so はこの PC では作れない。
