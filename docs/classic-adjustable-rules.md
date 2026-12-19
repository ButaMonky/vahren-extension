# 原作に合わせた決め事と、あとで変える場所

原作の作品を Ex で動かすために足した決め事の一覧です。**どれも、あとで作者が変えてよいものです。**
変えるときは、この表の「変える場所」を見てください。新しく決め事を足したら、ここにも1行足します。

言葉の説明：
- **決まりのデータ**：`prototypes/09_strategy/data/rules.json`。ゲーム全体の決め事を書くファイルです。
- **舞台**：戦場ごとのデータ（`stage_*.json`）。決まりのデータと同じ名前の欄を書くと、その戦場だけ舞台の値が使われます（舞台で上書きできる欄は `scripts/battle_sim.gd` の `STAGE_LOOK_RULES`）。
- **部品の欄**：原作式の技の部品（弾ひとつ）に書く欄です。一覧は `scripts/classic_skill.gd` の `FIELDS`。
- **照合値**：同じ戦闘を流したとき、必ず同じ結果になるかを確かめる値です。戦闘の計算を変えると変わることがあります。

## 見た目（照合値に関係しない）

| 決め事 | 原作の動き | 変える場所 | Issue |
|---|---|---|---|
| 画面の揺れの幅 | shake の数＝揺れるコマ数、幅は 2 ドット固定 | 部品の欄 `shake_power`（ドット、既定 2、上限 64）。強い技ほど大きくすると激しく揺れる | #2103 |
| 画面の揺れの全体の強さ | ― | 決まりのデータ・舞台の `classic_shake_scale`（1 で原作どおり、0 で揺らさない、2 で 2 倍） | #2103 |
| 技の強さで揺れを強める（Ex の仕組み） | ― | 決まりのデータ・舞台の `classic_shake_by_str`（0 で切る・既定。1 なら str 300% の技は 2 + 3×2 = 8 ドット）。計算は `scripts/classic_shot_looks.gd` の `shake_power_of` | #2112 |
| 揺れの細かい作り（5 コマごとに向きを返す、画面の端 160 ドットより内側の弾だけ揺らす、shake = on は 30 コマ） | 原作どおり | `scripts/classic_shot_looks.gd` の `SHAKE_ON_FRAMES`・`SHAKE_FLIP_FRAMES`・`SHAKE_SCREEN_MARGIN` | #2096 |
| 弾の絵を広げるときの拡大のしかた | 拡大は線形補間（滑らかに） | 決まりのデータ・舞台の `classic_shot_scale_filter`（`smooth`・既定／`pixel`）と `classic_shot_smooth_from`（この倍率を超えて広げたときに使う。既定 1.0＝拡大はすべて滑らか。2.0 と書けば従来の「2倍から」）。アニメの横並びは1コマを切り出して描く（`linear_frame_texture`） | #2053・#2522 |
| 絵の無い弾の描き方 | 描かない | 決まりのデータ・舞台の `classic_shot_blank`（`line`＝光の線で描く・Ex の既定、`none`＝描かない） | #2099 |
| 浮いた弾の地面の影 | 付けない | 決まりのデータ・舞台の `classic_shot_shadow`（true＝付ける・Ex の既定、false＝付けない） | #2099 |
| image = @@ | 使った人のユニットの絵を弾にする | `scripts/battle_view.gd` の `_caster_texture` | #2099 |
| 向きに合わせて回す絵（d360）の向き | 絵は上向きに描く決まり | `scripts/classic_shot_looks.gd` の `angle`（90 度足している所）。部品ごとには `d360_adj` で足せる | #2105 |
| 戦況の台詞：軍の方針（hold・advance・even・push・back）が変わると、兵が少し待ってから方針に合う台詞を話す | 待ちは 1〜（200 コマ × hold 0.6・advance 0.3・ほか 0.8 − 1）の乱数。技の台詞の後 75 コマは話さない。台詞の組を1つ選んで、その中から選ぶ。話した声は兵ごとに覚え（20000 回、新しく話すと 20 に縮める）、2 回まで選び直す。話した後は 1〜9 回話さない | 兵種の欄 `talk`、決まりのデータ（舞台でも可）の `talk_mood`（`period_frames`・`wait_scale`・`skill_hold_frames`・`voice_ttl`・`no_repeat`・`draws`・`gap_min`・`gap_max`）、`scripts/battle_talk.gd` | #2144・#2151 |
| 戦況の台詞の方針の決め方 | 兵種の戦力 `strength` の合計で R＝敵÷自軍。B＝btl_mode_coe×好戦の値、L＝btl_chargemode＋B、U＝btl_attackmode＋B。モード1：R<L で push、R<U で even、R>L+1 で back、ほか even。見直し 10 回までと、五分で残り時間 2 割未満は advance。好戦の値は勢力ごとでなく 1 つ（仮） | `talk_mood`（`mode_coe`・`kosen`・`charge_mode`・`attack_mode`・`think`・`early_checks`・`late_pct`）、`scripts/battle_talk.gd` の `_raw_mode`・`_recode` | #2144・#2151 |
| 戦況の台詞を話す兵の候補：兵ごとに初めて見たとき1回だけ決める | 原作の force_voice（on は必ず、数はその %）。盟主・放浪先・個人戦は未対応 | 兵種の欄 `talk_chance`（書かなければ 100）、`scripts/battle_talk.gd` の `_is_candidate` | #2168 |
| 戦闘の始まりの台詞：声の付いた台詞を1つだけ話す | 兵を混ぜて1人ずつ方針を1つ選び、台詞の先頭2つから声付きを探す。全身の絵の演出は後回し | 決まりのデータの `talk_mood.opening`、`scripts/battle_talk.gd` の `_opening` | #2144 |
| コマ送りの間隔 `anime_interval` を書かない・0 のときは 4 コマ | 原作も 4（0x59EBB4） | `scripts/classic_shot_looks.gd` の `ANIME_INTERVAL_DEFAULT` | #2148 |

## 戦闘の計算（変えると照合値が変わることがある）

| 決め事 | 原作の動き | 変える場所 | Issue |
|---|---|---|---|
| 技の mp が負 | 使うと MP が増え、最大 MP を超えて貯まる | `native/core/battle_core.h` の `vt_mp_enough`・`vt_spend_mp`。C++ なので CI で組み直す | #2092 |
| HP回復・MP回復が負 | 行動の回ごとに減り、HP が 0 以下で倒れる（毒でも減る）。MP は 0 で止まる | `native/core/battle_damage.cpp` の `vt_regen`。C++ なので CI で組み直す | #2108 |
| pair_next・just_next | 技を出すのと同時に、同じ所から同じ目標へ出す（pair_next は見た目用） | `native/core/classic_core.cpp` の `ClassicRunner::cast` | #2101 |
| next_order と rush | rush の i 発目は一覧の i 番目を出す | `native/core/classic_core.cpp` の `spawn_part`（`order_cursor = i`） | #2101 |
| 召喚の出る所 | 呼び手から目標の向きへ range（省略 96px）。簡易戦闘の処理だけは check があると目標の向こう側 32px | `native/core/battle_classic.cpp` の `order_classic_summon`（`reach`・`base`）。C++ なので CI で組み直す | #2114 |
| 召喚の光（出る時） | 呼び手から着く所へ 20×20 で speed（0 なら 8px/コマ）で飛び、着いたら部品の w・h・a に変わる。ユニットは着いてから time のコマで出る。光は time + anime × anime_interval で消える | `native/core/classic_core.cpp` の `CLASSIC_SUMMON_FLASH_SPEED`・`CLASSIC_SUMMON_FLASH_SIZE`・`classic_summon_flash_delay`・`step_summon_flash`。C++ なので CI で組み直す | #2243 |
| 召喚の兵種と場所 | 兵種と置く場所は発動の時に決める（原作の配置の予約）。光はその場所（最初の1体）へ飛ぶ。時が来て場所がふさがっていれば近くを探し直す | `native/core/battle_classic.cpp` の `plan_classic_summon`・`classic_pick_spot`。C++ なので CI で組み直す | #2243 |
| 弾から出た召喚と個人の上限 | 正規兵のような弾から出る召喚は summon_max を見ず、数にも入れない（軍の数 btl_unitmax だけ見る）。直接の召喚だけが summon_max を使う | `native/core/battle_classic.cpp` の `summon_child`（`classic_chain_summons`） | #2243 |
| 近接型と射撃型 | 最初の技の入口が func sword か forward なら近接型（敵へ寄る）。ほかは射撃型（近づかれると下がる） | `scripts/classic_skill.gd` の `melee_entry`（`scripts/combat_skill.gd` の `apply` が使う） | #2124 |
| 近接の技（func sword）が届く隙間 | 原作の hand_range（作品の context の unit_hand_range）。この作品は 16px | `scripts/classic_skill.gd` の `SWORD_HAND_PX`（check も range も無い sword だけ） | #2124 |
| 近接型の「隣に敵がいる」 | 最初の技が届く所まで寄ったら、行動するまで歩かない。ほかの技が届くだけでは止まらない | `native/core/battle_move_style.cpp` の `classic_latched`。C++ なので CI で組み直す | #2124 |
| 必殺技（special 1〜99）の回数 | 技ごとに数え、その技が special 回使われたら使わない。回復の技も同じ。コンピュータの陣営は、召喚でなければ体力が半分を切ってから | `native/core/battle_core.h` の `classic_special_spent`・`classic_special_count`。体力の条件は `native/core/battle_classic.cpp`。C++ なので CI で組み直す | #2140 |
| 原作の 1 秒のコマの数 | 1 コマに 1 回計算を進める。普段は 1 秒 25 コマ、高速（Z キー）で 100 | 決まりのデータ・舞台の `vt.frames_per_sec`（既定 100）。行動のゲージ・原作式の弾・滑り・吹き飛び・命令の遅れ・弾の絵のコマ送りがこの速さになる。計算は `native/core/battle_core.h` の `classic_frames_per_tick`、画面は `scripts/classic_shot_looks.gd` の `original_fps` | #2129 |
| 原作のコマで書いた数と、Ex の秒で書いた数 | ― | 原作式の技（部品の time・delay・speed など）とユニットの speed は原作のコマで数え、`vt.frames_per_sec` に合わせて速さが変わる。Ex の技（秒で書く欄）は変わらない。後からユニットや技を足すときは、どちらの単位かをそろえる | #2129 |
| 戦闘時間の上限 | context の btl_limit × 10 コマ（1 秒のコマの数で割ると秒） | 舞台の `time_limit_sec`（秒）。試しの戦闘の編成画面はこれを既定にする（`scripts/test_battle_picker.gd` の `stage_seconds`） | #2133 |
| リーダー・アシストスキルが付く時 | 戦闘の始めに1回だけ決める（戦闘中にレベルが上がっても変えない。原作の確認はまだ） | `scripts/classic_share.gd` の `share`（`scripts/battle_sim.gd` の setup が呼ぶ） | #2126 |
| 編成画面で作った隊長の技 | 兵種の技をそのまま使う | `scripts/battle_sim.gd` の `_leader_motion_types` | #2089 |
| 回復の部品が足すもの：add2 の並び（add_all で全部、無ければ1つ）か attr。状態異常の名前と all は状態異常の値、表に無い名前は何もしない | 原作 0x551490 の表 0x68D420 | `scripts/classic_skill.gd` の `heal_stat_of`、`native/core/battle_classic.cpp` の `classic_heal_one`・`classic_heal_apply` | #2172 |
| 体力の回復は戻した量を吸血の残り（heal_max）から引く。回復そのものは残りで止めない | 原作 0x551C79 | `classic_heal_one`（`classic_suck_used`） | #2172 |
| 魔力の回復は 0〜最大で止める（最大を超えた分も戻す）。魔力吸収は止めない（相手は負にもなる） | 原作 0x551490・0x578B70 | `classic_heal_one`、`native/core/battle_damage.cpp` の `classic_apply_status` | #2172 |
| 新方式（原作式の技でない道）の吸収で MP を足す | 最大で止めるが、もう超えている分は減らさない（原作式の技は上の行） | `native/core/battle_core.h` の `vt_mp_add_capped` | #2092 |
| 全軍の撤退：敵の部隊の戦力 ÷ 自軍の戦力 > T で、その陣営が全員逃げる | 原作 0x447DFE〜0x447E56・0x44CF80（T は kosen と btl_retreat_coe） | 決まり `rules.vt.army_retreat`・`army_retreat_coe`・`army_kosen`・`army_review_frames`、兵種の欄 `strength`、`native/core/battle_squad_ai.cpp` の `update_army_retreat` | #2181 |
| 軍の作戦：CPU の部隊は陣営の作戦で狙う敵の部隊を決める（1＝戦力最大/最小に集中、2＝近い順に分散、3＝兵が1人で追う）。開戦時に原作が待つ条件（回復中の兵がいる間）は省いた | 原作 0x44AE70・0x44B240・0x44BBB0・0x44CD70（研究 REF_BATTLE_AI_MORALE §Z・§AD〜§AF） | 決まり `rules.vt.army_tactics`・`army_battlemode`・`army_mode_coe`・`army_chargemode`・`army_attackmode`・`army_raidback`・`army_kosen`、`native/core/battle_army_tactics.cpp` | #2425 |
| 軍の作戦・全軍の撤退の見直しの間隔 | 原作 200 コマ、context の unit_keep_form が on なら 400（0x44790A〜0x44792B） | 決まり `rules.vt.army_review_frames`（既定 200。以前は仮の 320） | #2425 |
| 原作の動きの部隊の見直し・まとまりの確認のコマ | 1 秒のコマの数 `rules.vt.frames_per_sec` で刻みに直す（以前は 100 で固定） | `native/core/battle_core.h` の `classic_ticks` | #2425 |
| 軍の作戦の部隊の進み方：命令の時に狙いの位置へ隊列の枠を作り、兵それぞれが自分の枠まで自分の道・自分の速さで歩く。着いた後は次の命令まで待つ。枠の並べ方は原作 0x5699C0（列の数 ⌈√人数⌉、1 列目が行き先で後ろへ下がる、列の中は真ん中→右→左、端数の列は半分ずらす、間は1マスか半径の 2.1 倍）。隊列の種類（横一列・×0.66）と troop_sort の欄は Ex にまだ無い | 原作 0x569730 → 0x5699C0 → 0x5769B0（列の数は √人数、breast_width。§22.5・§AH） | `native/core/battle_army_tactics.cpp` の `army_march`、`battle_move_style.cpp` の `move_classic` | #2425 |
| 接敵したての先制：歩いてきた兵（歩数 > 0）が隣のマスの敵に新しく出会ったら、行動のゲージを待たずに近接（sword、special なし）の技を出す。近接型はいつも、ほかは CPU の兵で R(0,100) < brave のときだけ。歩数は原作式の技の兵すべてで数える。人が動かす兵は近接型だけ（原作は選んでいる技が近接のとき）。原作が吹き飛ばしの1コマ・歩けなかった1歩で歩数を1減らす所は省いた | 原作 0x57AD56〜0x57AEAD → 0x57BBA0、brave は 0x571B70 → 0x585430（既定 50） | 決まり `rules.vt.first_strike`（既定 on）、兵種の `brave`、`native/core/battle_classic.cpp` の `classic_first_check`・`classic_first_fire` | #2425 |
| 騎兵などの距離を保つ動き：兵種に `cavalry_range`（px）を書いた CPU の兵は、狙いがそれより遠いと立ち止まり、近づかれるか撃たれて間もない（144〜151 コマ）と escape_run の 2 倍下がる。部隊の命令の回は cavalry_range + 100 以内なら止まったまま。軍の様子（騎兵の割合・体力・敵の編成）で使わない間がある。命令で歩き出したら1マス歩くまで判断しない | 原作 0x57DD10・0x57DEE0・0x44A260（研究 REF_BATTLE_AI_MORALE §W・§AG） | 決まり `rules.vt.cavalry_range`（既定 on）、兵種の `cavalry_range`、`native/core/battle_move_style.cpp` の `classic_cavalry`・`update_army_cavalry` | #2425 |
| 回復役の相手の選び方：1人を選ぶ回復は、体力なら体力の割合の低い順（吸血の残り heal_max が尽きた人は外す）、魔力なら魔力の割合の低い順、状態の治療なら値 ≤ 0（0 も入る）の近い順に並べ、候補が5人以上なら先頭4人を混ぜて、届く（random_space_min 以上・range 以下）最初の1人を選ぶ。全体の回復は距離の両端を含む。能力強化は今の値の大きい順（前から）。切ると体力は失った量の多い順（前のまま）。動き方 classic の CPU の兵だけ。軍全体の治療役の割り当て（需要の数え方と順番）は計算だけ入れ、動きにはまだ使わない | 原作 0x57F570・0x57F84B〜901・0x599330〜599580・0x57FC90、軍の割り当て 0x44A800（研究 REF_BATTLE_AI_MORALE §O・§P・§Q） | 決まり `rules.vt.classic_support_ai`（既定 on）、兵種の `heal_max`、`native/core/battle_classic.cpp` の `classic_support_pick`、`native/core/battle_army_tactics.cpp` の `army_cure_plan` | #2425 |
| 突撃の駆け込み：突撃の技は弾として出さず、目標へ当たりを1回すぐ与え、撃ち手が目標へ駆け込み（距離×slide%、0 なら 100%）、次の部品（next）を出す（next_first があれば始めに、無ければいちばん遠い所に着いた瞬間に）。溜めの減りは h＝max(1, height)。切ると今までどおり（突撃の技を rush 回撃つ） | 原作 0x57E1D0・0x579290・0x550E70 | 決まり `rules.vt.charge_dash`（既定 on）、`native/core/battle_classic.cpp` の `classic_charge_dash` | #2425 |
| 投げる弾（throw・arc）の絵を、画面の上の進む向き（高さを含む）へ毎コマ向ける | 原作 0x54C0B0〜0x54C12C（rotate が 0 のとき） | `native/core/classic_core.cpp` の `classic_shot_climb`、`scripts/classic_shot_looks.gd` の `throw_heading` | #2187 |
| homing を真偽で書いた部品は true＝on（180 度）・false＝off（0）として読む | 原作の on/off（0x59B2FB） | `scripts/classic_skill.gd` の `native_part`（HOMING_WORDS） | #2194 |
| 速さのある回復は弾として選んだ味方へ飛ばし、その味方に当たった時に回復する（speed 0 はすぐ回復） | 原作の回復の弾（0x551490） | `native/core/battle_classic.cpp` の `resolve_classic_heal`・`victims` | #2198 |

## まだ切り替えの欄が無いもの

「戦闘の計算」の表のものは、今は決まりのデータで切り替えられません。変えたくなったら、その行の「変える場所」を直すか、
切り替えの欄（決まりのデータの名前）を足す Issue を立ててください。

通常弾の部品の bright は vt_draw なしでも原作の描き方（画像があれば RGB に頂点色を足して通常のα合成）。変換ツールの vt_draw は ground の分類用だけに残る（#2251）。
