# #534 戦略イベントの条件を Lua を書かずに作る

- 担当：Claude
- 起点：cf06a1e
- ブランチ：claude/event-condition-builder

## 変えたこと
- 条件の場面に「条件の作り方：選んで作る／Lua で書く」を足した（RPGツクールの条件分岐のように、選ぶだけで作れる）。
- 選んで作る：「遊んでいる勢力」「直前の選択肢で選んだ値」「直前の戦闘の結果」のどれかが、［値］で「ある／ない」。値は勢力の一覧・このイベントの選択肢の値・勝ち／負けから選ぶ。今のイベントの評価で使える関数（faction_id・choice_value・battle_result）だけを使う。
- 選んだ内容から Lua（例 `return faction_id() == 'blue'`）を作って保存し、下に小さく見せる。開き直すと、この決まった形の Lua は選んだ形で出る。自由に書いた Lua は「Lua で書く」で開く。
- 行き先の見出しを「当てはまるとき（true）の行き先」「当てはまらないとき（false）の行き先」にした。

保存の形（lua の文字列）と評価の仕組みは変えていない。Issue にある拠点の持ち主・月・お金などの条件は、評価側に関数がないため今回は入れていない（評価側に関数を足すときに選択肢へ追加する）。

## 変えたファイル
- prototypes/09_strategy/scripts/strategy/event_condition_builder.gd（新規）
- prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd（条件の場面の欄だけ）
- prototypes/09_strategy/tests/editor_event_condition_builder.gd（新規）

## 試験（Linux）
- editor_event_condition_builder 13/0（新規。作った Lua を実際のイベントの評価で動かし、勢力ごとに行き先が分かれることも確認）
- editor_event_preview_entry 23/0（画面あり、画像で確認）、editor_story_route_inspector 9/0、check_chapter_end_links 14/0、editor_cutscene_distortion 33/0、editor_cutscene_glow 44/0
- editor_campaign_result_cinematics は 26/1（「字幕の位置と文字の項目を選ぶ」）。字幕の画面の項目で、この変更では触れていない。起点での結果は未確認。

## 未確認
- Windows 実機での見た目。
