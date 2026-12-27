# #2834 系統B：章の Lua で主技を替えた後も、前の主技を持っている扱いになる（報告）

- 起点：prototypes-02-09 の 7c2b782e。ブランチ：claude/fix-2834b-lua-main-replace。

## 原因
`person_has_skill` が読む表 `person_skill_sets`（「人材ID\t技ID」の表）は、`set_person_combat_form` で1つ目の技を替えたとき、新しい技を足すだけで前の1つ目の技を消していませんでした。本体（core.gd）は前の1つ目の技を残さないので、表だけが古いままでした。
- 同じ Lua の中：`scenario_event.gd` の Lua 側の `set_person_combat_form`
- 直後の条件：`scenario_event.gd` の、場面の後に表を作り直す所（変更前の1つ目の技で比べていた）

## 直し方
両方で、前の1つ目の技が新しい技と違えば表から消すようにしました。直後の条件の表は、昇格で替えた後の1つ目の技を使って、覚える・忘れるを比べます。1つ目の技はほかの技に入らない決まり（1つ目にした技はほかの技から外す）なので、消してよいです。

## 範囲
Issue の「合成条件」（兵種31技＋同じIDの技で枠を使い切る件）は、戦闘の組み立ての話で系統 D と重なるので、ここでは扱っていません。

## 試験
`tests/check_person_extra_skills.gd` に `_replace_main` を足しました（同じ Lua の中・直後の条件・主技を空にした場合）。

| 版 | 結果 |
|---|---|
| 直す前 | 34 成功、3 失敗 |
| 直した後 | 37 成功、0 失敗 |

関連：`check_chapter_person_promotion` 11/0、`check_issue_2672_learn_skills` 72/0。C++ は変えていません。
