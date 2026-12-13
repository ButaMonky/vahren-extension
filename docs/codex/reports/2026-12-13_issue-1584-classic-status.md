# #1584 原作式の技 段階6：能力を上げる技（func status）

- ブランチ：`claude/classic-status`（`claude/classic-summon` の上）
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.7

## したこと
- 新しい部品 `scripts/classic_status.gd`：原作の func=status の技（リーダー・個人・部隊・アシスト）の欄を読み、兵種の値を変えた写しを返す。
  - 能力（hp・mp・attack・defense・magic・magdef・speed・dext・move・hprec・mprec）は `time` % 上げる（10 なら 110%、−100 なら 0）、`direct` なら足す数。
    - 公開の説明は「125 なら 125%」だが、作者のデータの書き方（ほとんどが 100 以下・負の値もある）に合わせて「上げる %」と読む（仮。指摘を受けて直した）。
  - 状態・属性の耐性と summon_max は足す数（耐性は 100 で 10、−100 で 0）。`add2` で複数、`yorozu` で能力ごとの値。
- `scripts/battle_sim.gd`：戦闘の始めに、隊長には「自分の個人・部隊の部品＋部下のアシストの部品」、部下には「隊長のリーダー・部隊の部品＋自分の個人の部品」を当てた型を作る。同じ組は1つの型を分け合う。
- C++ と途中保存は変えていない（型は戦闘の始めに作るので、途中保存の版も上げない）。

## データの形（仮）
兵種の欄 `classic_status`（隊長だけに足すなら部隊の `leader_classic_status`）に、func=status の技の欄を辞書で並べる。変換の道具が原作の技をここへ写す。

## 試験
| 試験 | 結果 |
|---|---|
| check_classic_status（新規） | 20 / 失敗 0 |
| check_classic_*・editor_classic_*（ほか 10 本） | すべて失敗 0 |
| check_strategy | hash 9d4e0516a15f36f1（変わらず） |
| 途中保存・巻き戻し（checkpoint 26、rewind 101、rewind_lua 88、after_switch 19、flood 16、objects 16） | すべて失敗 0 |
| 新方式（vt_damage 41、vt_mp・vt_action_speed・vt_stat_names・vt_status の照合値） | 変わらず |
| 技・召喚・成長（ally_heal・ally_buff・homing・piercing・chain・area・hooks・b04・seal・技の制作・summon_wave・summon_skill_editor・growth_foundation） | すべて失敗 0 |

## まだのこと
- `training`・`movetype`（と `add`）、`value`（意味が公開の説明に無い。作者のデータで 151 回）。
- 戦闘中は値が変わらない（隊長が倒れても残る。仮）。戦闘中の召喚で出たユニットには効かない。
- 旧方式の作品では hp・attack・defense・move だけ効く。
- 命中で状態異常を付ける `add`・`add_per`（原作式の弾から）は別に確かめる。
