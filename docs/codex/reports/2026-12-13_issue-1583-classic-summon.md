# #1583 原作式の技 段階6：召喚

仕様書：docs/codex/tasks/CLASSIC-SKILL.md §2.6（この PR で足した）。ブランチ `claude/classic-summon`（PR #1707 の `claude/classic-afterdeath` の上）。

## 決めたこと（作者の不在中に、おすすめで決めた）
- **A 案**：原作式の召喚は、今の召喚の仕組み（`summon_wave`）とは別に C++ の中で直接出す。理由は #1583 のコメントに書いた（大きな計画を待たずに移植を進められる。後でつなぎ直せる）。作者が戻って別の判断をしたら直す。

## 作ったもの
- `native/core/battle_core.*`：`func summon` の技を使うと注文を積み、刻みの終わりに `resolve_classic_summons` で出す（出す所・兵種の選び方・上限は解析資料 §16.1）。呼び手が倒れたら、原作式の技で呼んだ生きているユニットも倒れる。置き場所の計算 `summon_positions_at` を、今の召喚と分け合う形にした（今の召喚の動きは変えていない）。
- `native/core/classic_core.h`：部品の `summon_type`・`summon_list`・`summon_level`・`special`。
- `native/core/battle_checkpoint.cpp`：途中保存に召喚の欄を足した（ユニットの `classic_summon_level`・`classic_summons`、部品の召喚の欄）。
- `native/godot/battle_native.*`：部品の召喚の欄と兵種の `summon_max` を受け取る。`get_classic_summon_levels()` を足した。
- `scripts/classic_skill.gd`：`func summon` の部品の `add`・`add2` を型の番号にする。`summon_level` を戦闘で効く欄にした。
- `scripts/classic_skill.gd` の欄のまとまり：「召喚・倒したとき」を「大きな機能」（保存だけ）から分けた。
- `scripts/strategy/unit_roster_editor.gd`：兵種の `summon_max` の説明を「原作式の召喚の上限」に直した（0 は既定の 12）。
- `scripts/battle_sim.gd`：呼んだユニットにレベル（呼び手のレベル × summon_level %）の強さを入れる。原作式の召喚がある戦闘は呼び手の番号を読む。

## 仮に決めたこと
- `summon_max` の既定は 12（実機で見た値）。`summon_level` 0 は 100%。`range` 0 は 32px。斜めの向きは成分 ±1。
- 出す所がふさがっていたら、まわり1〜3マスの空いた所に置く。

## まだ入れていないもの
- 召喚の部品の `time`（作者のデータで多く使われているが、意味が解析資料に無い）。
- 召喚の部品の `next`、呼んだユニットが持つ原作式の技、Lua からの召喚。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| C++ `classic_battle_test`（召喚：数・順の選び方・出す所・強さ・上限・special・途中保存・呼び手が倒れたとき を追加） | 失敗 0 |
| C++ 単体試験の残り6本 | すべて失敗 0 |
| `tests/check_classic_summon.gd`（新規） | 15 成功・0 失敗 |
| 原作式の技の試験（afterdeath 11、cancel 12、heal 7、lua 62、missile 20、motion 13、skill 155、editor 7、editor_tree 55） | すべて失敗 0 |
| 今の召喚の試験（summon_wave 11、summon_skill_editor 23、summon_cast_lifecycle 42、summon_skill_particles 20） | すべて失敗 0 |
| check_strategy の照合値 | `9d4e0516a15f36f1`（本線と同じ） |
| 途中保存・巻き戻し6本、弾・回復・新方式など16本 | すべて失敗 0 |
| 兵種の制作画面（unit_roster 2本） | すべて失敗 0 |

- `editor_summon_battle_view` は 600 秒で終わらず、確かめられなかった（画面を描く試験。原作式の技は使わない）。

- 既存の試験の期待を変えた所：途中保存の版（下の「途中保存の版をまとめた」を参照）（`check_classic_lua`・`check_classic_motion`・`check_classic_cancel`・`check_classic_afterdeath`・`classic_battle_test`）。

## 組み立て
- Windows 用 DLL：`%LOCALAPPDATA%\CodexCpp\build-classic` で組み立てた。Linux 用 .so はこの PC では作れない。

## 途中保存の版をまとめた（作者の方針 2026-12-13）
- 作者の方針：完成前は版上げと古い形からの変換を作らない。古い途中保存は読めなくてよい。互換は公開前に一度だけ固める。
- これに合わせ、段階4〜6（#1694・#1701・#1707・この PR）で版35・36・37・38 と上げてきた分を、**版35の1つ**にまとめた（`VERSION = 35`、原作式の技の戦闘は版35で書く）。今後、原作式の技の欄を足すときは、版を上げずに版35の分岐の中に足す。
- 原作式の技を使わない戦闘の途中保存は前と同じ版・同じ中身（`check_vt_mp`・`check_vt_action_speed` の照合が同じ）。
- 確かめたこと：C++ 単体試験7本、原作式の技の試験8本、途中保存・巻き戻し3本、新方式2本、check_strategy の照合値、すべて失敗 0・同じ。
