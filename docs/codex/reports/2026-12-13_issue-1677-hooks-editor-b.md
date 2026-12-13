# #1677 合図 H5b：画面での「踏みとどまる」と「常にかかる状態」・見本

担当：Claude Duet　ブランチ：claude-duet/1677-hooks-editor-b　起点：prototypes-02-09（#1675 取り込み後）

## 内容
- 状態（効果）の画面に「踏みとどまる」のチェックを追加しました（`ScenarioEffect_endure`）。入れると `endure: true`、外すと欄を書きません。
- 技の画面で、常に効く技に「常にかかる状態」の行を足せるようにしました。
  - 状態は一覧から選びます（続く時間を持つ状態だけ。内蔵の状態も選べます）。重ね数は 1〜16 で、1 のときは欄を書きません。
  - 8行まで。続く時間を持つ状態が作品に無いときは、足すボタンを押せず、理由を出します。
  - 状態の行があれば、合図を全部消しても正しい技です。状態の行を全部消して合図も無いときは、合図を1つ戻します（常に効く技が何もしない形にならないように）。
- 見本「技の稽古」に、状態「踏みとどまる」（b04_last_stand、endure あり）と、常に効く技「踏みとどまる真の姿」（b04_true_form）を足しました。踏みとどまったとき1回だけ `battle_event("真の姿")` を呼びます。人材には付けていないので、今の稽古の編成は変わりません。

## 決めたこと（あとで変えやすい形を選びました）
- 状態の画面のチェックの文言は「倒れる代わりに体力1で残る（1重減る）」。
- 「常にかかる状態」の新しい行は、まだ使っていない状態のうち一番前のものを入れます。

## 確かめたこと
- 新しい試験 tests/editor_hooks_editor_b.gd（実際のクリックとキー入力）：成功 13、失敗 0
- tests/check_hooks_sample.gd：成功 11、失敗 0（見本の確認を追加）
- 回帰：editor_skill_hooks 19、editor_b04_skill_sample 28、editor_lua_author_reference 22、editor_scenario_effect_ux 20、editor_scenario_effect_builtins 11、editor_skill_hit_lua 47、editor_classic_skill_tree 終了コード0、check_b04_skill_sample 26、check_battle_hooks_cast 39、check_battle_hooks 110、check_effect_data 31。すべて失敗 0。
- check_strategy の照合値 9d4e0516a15f36f1 は変わっていません。
