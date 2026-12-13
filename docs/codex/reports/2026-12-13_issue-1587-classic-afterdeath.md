# #1587 原作式の技 段階6：倒したときに出す部品（afterdeath）

仕様書：docs/codex/tasks/CLASSIC-SKILL.md §2.5（この PR で足した）。ブランチ `claude/classic-afterdeath`（PR #1701 の `claude/classic-skill-4c` の上）。

## 作ったもの
- `native/core/classic_core.*`：当てる処理を `strike` にまとめ、倒したら `afterdeath` の部品を撃ち手から倒した所へ向けて出す。`afterdeath_kind` で召喚物・物も対象にできる。`afterdeath`・`collision` で出す部品は rush を見ず、飛び道具として動く（弾の `plain`）。
- 部品を指す一覧を `ClassicPart::list(i)` にまとめた（0〜5 が next、6 が collision、7 が afterdeath）。
- 世界とのつなぎ `ClassicWorld::hit` は「倒したか」を返す。`unit_kind` で相手の種類（普通・召喚物・物）を返す。
- `native/core/battle_checkpoint.cpp`：途中保存を版37に（部品の afterdeath・afterdeath_kind、弾の plain）。
- `native/godot/battle_native.cpp`：`afterdeath_kind` を受け取る。Lua の部品の一覧も 7 番までつなげる。
- `scripts/classic_skill.gd`：`afterdeath` を部品を指す欄（戦闘で効く）にし、`afterdeath_kind` を足した。「Lua で書くと」では collision・afterdeath の所に、まだ書けないという1行を出す。

## 仮に決めたこと
- 撃ち手が倒れていたら、倒した弾の所から出す。
- 出た弾は倒した弾と同じ発動の組に数える。
- collision の部品も rush を見ないようにした（PR #1701 では rush を見ていた。原作の説明に合わせた）。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| C++ `classic_shot_test`（afterdeath・相手の種類4通り・collision の1発を追加） | 失敗 0 |
| C++ `classic_battle_test`（版37） | 失敗 0 |
| C++ 単体試験の残り5本 | すべて失敗 0 |
| `tests/check_classic_afterdeath.gd`（新規） | 11 成功・0 失敗 |
| 回帰 | 後で記入 |

- 既存の試験の期待を変えた所：途中保存の版 36 → 37（`check_classic_lua`・`check_classic_motion`・`check_classic_cancel`・`classic_battle_test`）。

## 組み立て
- Windows 用 DLL：`%LOCALAPPDATA%\CodexCpp\build-classic` で組み立てた。Linux 用 .so はこの PC では作れない。
