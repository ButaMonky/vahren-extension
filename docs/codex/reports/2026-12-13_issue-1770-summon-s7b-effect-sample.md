# #1770 召喚の技：効果の画面の欄・手引きの例・見本（S7b）

担当：Claude Duet　仕様：BATTLE-SUMMON-SKILLS §10・§13 S7（#1767 の続き）

## 変えたこと
- 効果を作る画面（scenario_effect_editor.gd）
  - 「狙われない」のチェックを足した。外すと欄ごと消す（踏みとどまると同じ）。
  - 「召喚の上限を足す」の行を足した。足す数（-99〜99）・数えるもの（どれでも／使った回数／出た数／今いる数）・技（どの召喚の技でも／作品の召喚の技）を選べ、4行まで足せる。「どれでも」に戻すと what・skill を消し、全部消すと summon_limit の欄ごと消す。
- 作者向けの一覧（lua_author_reference.gd）に組み合わせの例を3件足した。
  - 技の発動「summon_count{...}　陣営の召喚物が5体未満のときだけ使える」
  - 技の命中「summon_unit{...}　並べた兵種からランダムに1種を呼ぶ」（pick_random）
  - 技の命中「skill_copy(...)　敵の技を奪って味方に渡す」
  - 「並行世界の同一人物」「援軍の幻」は前の段で入っている。
- 見本（b04_skill_sample/scenario.json）に技3件「霊を呼ぶ」「写し身の召喚」「同一人物の反発」と状態「狙われない」を足した。人材には付けていない（今の稽古の編成は変わらない）。「霊を呼ぶ」は見本の兵種「稽古相手」を呼ぶ（兵種は増やさない）。
- 作品の検査（scenario_authoring.gd）が、人材を呼ぶ技（unit を持たない）で止まっていたのを直した。名指しの人材が作品にいなければ「召喚の技「…」で選んだ人材「…」が見つかりません。」と知らせる。
- Q6（#1764）で unit_hp などの説明を「技の命中・ギミックの開始」の両方に載せたため、check_target_select_lua の一覧の確認が1件落ちていた。利用場所を読む関数 entry_contexts で見るように直した。

## 試験
| 試験 | 結果 |
|---|---|
| editor_effect_summon_rows（新規、実際のクリックとキー） | 10/0 |
| check_summon_sample（新規） | 9/0 |
| editor_lua_author_reference | 27/0 |
| check_target_select_lua | 35/0（直す前 34/1） |
| 仕様 §13 の全段階の回帰（check_summon_wave ほか 24 件） | すべて失敗 0 |
| 効果の画面の試験（editor_scenario_effect_ux・builtins、check_scenario_effect_defs・binding） | すべて失敗 0 |
| 見本の試験（check_b04_skill_sample・editor_b04_skill_sample・check_hooks_sample・check_rewind_bomb_sample） | すべて失敗 0 |
| check_strategy | hash 9d4e0516a15f36f1（変わらず） |
| check_determinism | CHECKSUM cb28a9fe94cc8b20（変わらず） |

## 残り
- 人材の画面の常に効く技の一覧は S6 の後。
