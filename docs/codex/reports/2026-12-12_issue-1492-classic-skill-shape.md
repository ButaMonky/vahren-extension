# #1492 原作式の技 段階1：保存の形と検査

- ブランチ：`claude/classic-skill-1`（起点 prototypes-02-09）
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §1・§3・§6（PR 1498）

## したこと
- `scripts/classic_skill.gd`（新規）：欄の表 `FIELDS`（欄・日本語の名前・型・段階・一行の説明、103 欄）、技の形の検査 `shape_problem`、部品の参照の確認 `reference_problem`（同じ技の部品名と `技ID#部品名`、輪は許す）、知らない欄の一覧 `unknown_fields`。
- `scripts/combat_skill.gd`：`valid()` で kind `classic` を `Classic` に任せる。今は名前・説明・入口・部品・発動条件の Lua だけを受ける（命中時の Lua などは段階2）。`native_method("classic")` は `supports_classic_skill`。戦闘ライブラリにこの関数が無い間は、今の門（`_supported_personal_skill`）で普通の兵として出る。
- `scripts/strategy/scenario_authoring.gd`：作品の検査で、原作式の技の形と参照の問題をそのまま伝える。
- `scripts/strategy/combat_skill_editor.gd`：原作式の技を開いたときは名前と案内だけを出す。今の種類の欄（射程など）を書き足して技を壊さないため。部品の欄の画面は段階7（#1497）。

## 確かめたこと（Windows の Godot 4.7.2、headless）
| 試験 | 結果 |
|---|---|
| tests/check_classic_skill.gd（新規） | 131 成功・0 失敗 |
| tests/editor_classic_skill.gd（新規） | 7 成功・0 失敗 |
| tests/check_combat_skill_editor.gd | 10 成功・0 失敗 |
| tests/check_b04_skill_sample.gd | 26 成功・0 失敗 |
| tests/check_ally_buff_skill.gd | 31 成功・0 失敗 |
| tests/check_homing_skill_editor.gd | 15 成功・0 失敗 |

- C++ は変えていない。原作式の技を持たない作品の動きは変わらない（今の技の検査の道は通らない分岐を足しただけ）。

## 残り
- 段階2（#1493）：弾の基本（C++）。#1482 の新方式の式の後。
- 知らない欄を読み込み時に警告として出す場所（作品を開いたときの知らせ）は段階7のエディターと一緒に決める。
