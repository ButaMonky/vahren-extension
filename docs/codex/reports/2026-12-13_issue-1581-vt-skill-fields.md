# #1581 技の編集画面に新方式の戦闘の欄

仕様書：docs/codex/tasks/BATTLE-VT-COMBAT.md §3〜§5。担当：Claude Duet。

## 作ったもの
- `scripts/strategy/combat_skill_editor.gd`：今の技の編集画面に「新方式の戦闘」の欄を足した。
  - 威力の元 `str`：種類（攻撃・魔力・攻撃＋魔力・攻撃＋技量・魔力＋技量・固定の量）と%。保存は `{"type": …, "pct": …}`。「指定なし」は欄を消す（新方式では攻撃の100%として読む）。文字の書き方 `"attack*80"` も読める。
  - 属性 `attr`：`data/attributes.json` の一覧から選ぶ。一覧に無い今の値も残して選べる。表示名で書いた値は、同じ属性を選び直しても書き換えない。
  - 使う魔力 `mp`（0 で欄を消す、原作の −1 も入る）、掛ける状態 `add`（「、」「,」で区切る。配列で保存）、状態の確率 `add_per`（100 で欄を消す）。
  - 出すのは、新方式の作品（`combat: "vt"`）か、技にもう欄が書いてあるときだけ。旧方式の作品は今までの画面のまま（今ある試験の「欄は今までと同じ」を守るため）。補助・召喚・常に効く技・原作式の技には出さない。
- `scripts/strategy/scenario_authoring.gd`：作品の検査で、`str` の種類・%、`attr`、`mp`（−1 以上）、`add`、`add_per`（0〜100）の誤りを知らせる（`_vt_skill_problem`）。Issue の「触るファイル」には無いが、合格条件の「str の種類の誤りは作品の検査で知らせる」に要るため足した。原作式の技は今までどおり Classic の検査。
- 新規 `tests/editor_vt_skill_fields.gd`。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| `tests/editor_vt_skill_fields.gd`（新規） | 29 成功・0 失敗 |
| 技の編集画面の試験（check_combat_skill_editor・heal・homing・area・piercing・summon・f8、editor_classic_skill ほか） | すべて失敗 0 |
| 技の画面を使う editor_* の試験 40本ほど | 失敗は editor_lua_author_reference・editor_projectile_volley・editor_skill_workspace・editor_strategy_author_menus の4本で、どれも本線でも同じ数だけ失敗する（3本は既知の失敗の一覧にある） |
| check_authored_scenario_roundtrip・check_vt_damage・check_vt_mp・check_classic_skill | すべて失敗 0 |

## 残り
- `add`・`add_per` を戦闘で効かせるのは段階④（#1579）。この画面は保存と検査まで。
- 混合の割合 `str_ratio` の欄は Issue に無いので出していない（書いてあれば保存で残る）。
