# 合図 H5a：スキルエディターの合図の欄・作者向けの一覧・見本（#1608、Claude Duet）

仕様書：`docs/codex/tasks/BATTLE-HOOKS.md` §7・§9 H5 のうち H3（C++ の HA）に依らない分。基準 `prototypes-02-09` 4e8b627f、ブランチ `claude-duet/1608-hooks-editor`。C++ の変更はありません。

作者は就寝中で「自分で進めて」と任されたので、仕様に書かれていない点はおすすめで決め、理由をここと #1482 に残します（後から変えられます）。

## できたこと
- 「技を追加 ▾」に「常に効く技を追加」。新しい技は合図「攻撃を受けた」で受けたダメージの半分を経験値にする形（見本と同じ）から始まる。常に効く技には攻撃の欄・下見を出さず、説明と合図の部品だけを出す。
- 新規 `scripts/strategy/combat_skill_hooks_panel.gd`（合図の部品）。どの種類の技の欄の下にも置く（原作式の技は専用の画面なので置いていない）。1行＝1件、最大16件：合図の一覧（§1 の日本語の名前と「（watch から呼ぶだけ）」）・名前・回数・秒・合図ごとの条件・「Lua…」・削除。最後に「＋ 合図を足す」。欄の誤りは部品の下に出す。
- 合図の Lua の窓（「命中時の Lua」と同じ形）。保存のときに組み立てて、誤りがあれば保存しない。「Lua関数一覧…」は場所「合図」で開く。
- 作者向けの一覧に場所「合図」と9件（合図の一覧・watch・unwatch・hook_unit・hook_other・hook_amount・hook_on ほか・battle_event・盾の心得）。
- 見本 `b04_skill_sample` に「盾の心得」（`b04_guard_lesson`）。人材には付けていない。

## 決めたこと
1. 設定の列は約 430px と狭いので、1件を「合図・Lua・削除」「名前・回数・秒」「条件」の行に分けた。
2. 「触れた」の条件は、画面では隙間と相手の向き（敵・味方・両方）だけを出す。相手の番号・人材・同じ人物（`to`・`origin`・`same_origin`）は JSON に書いたものをそのまま残す（使う人が少なく、欄が増えすぎるため）。
3. 新しい行は「攻撃を受けた」と説明のコメントの Lua で始める。「区域に入った・出た」に変えたときの区域の名前の初めの値は「区域1」、「体力が○％を切った」は 50。合図を変えると、その合図で使えない条件は外す。「（watch から呼ぶだけ）」に変えて名前が無ければ「合図1」などを入れる。
4. 常に効く技の最後の1件は消せない（合図の無い常に効く技は誤りのため）。ほかの技で全部消すと `hooks` の欄を書かない（保存の形は今までと同じ）。回数・秒の 0 は書かない。
5. 合図の Lua の窓には、命中時の Lua のような「試す」は付けていない（合図ごとに読める値が違い、試しの値の欄が多くなるため）。必要なら後で足す。
6. Issue に書かれた `origin_of` は戦闘側（battle_sim）の関数で Lua からは呼べないので、一覧には入れていない。
7. Lua で読める情報は増えていないので、LUA-INFO-CATALOG.md は変えていない。

## 試験
| 試験 | 成功 | 失敗 |
|---|---:|---:|
| `editor_skill_hooks`（新規。本物のクリックとキー：常に効く技を足す、行を足す、下矢印と Enter で合図を選ぶ、条件の欄の出し分け、名前・区域・回数・Lua を打つ、保存と再読込、槍突きに足して消す） | 19 | 0 |
| `check_hooks_sample`（新規。見本が正しい・兵種へ写すと合図だけ渡る・人材に付けていない・一覧の合図の例9件が組み立てられる・新しい常に効く技が正しい） | 7 | 0 |
| §9 の回帰（`check_battle_timers`・`check_battle_rewind`・`check_battle_rewind_lua`・`check_skill_hit_lua`・`check_extended_skill_hit_lua`・`check_target_select_lua`・`check_ally_buff_skill`・`check_growth_lua`・`check_summon_wave`・`check_battle_awakening_scene`・`check_battle_checkpoint`・`check_battle_objectives_2`・`check_b04_skill_sample`・`editor_skill_hit_lua`・`editor_lua_author_reference`・`check_strategy`） | すべて成功 | 0 |
| ほか（`check_battle_hooks`・`check_rewind_bomb_sample`・`check_battle_event_entry`・`editor_b04_skill_sample`・`editor_skill_exp_steal`・`editor_classic_skill`・`editor_classic_skill_tree`・`editor_skill_workspace`・`editor_skill_cast_lua`・`editor_skill_hit_lua_help`・`editor_skill_impact_followup`・`editor_skill_cases_author_runtime`） | すべて成功 | 0 |

## 残り（H5b、H3 の後）
状態の「踏みとどまる」チェック、常にかかる状態の行、見本「踏みとどまる真の姿」、合図「技を使った」「踏みとどまった」の一覧の行。
