# Issue #2425 ① 軍の作戦（原作の CPU の部隊の狙い方）報告

## 変えたこと
- `native/core/battle_army_tactics.cpp`（新規）：原作の軍の作戦 0〜3 を陣営ごとに動かす（`rules.vt.army_tactics`、既定は切）。
  作戦1＝戦力の合計が最大/最小の敵の部隊へ集中、作戦2＝くじの順に近い敵の部隊へ散らす、作戦3＝部隊の狙いを外し兵が1人で追う。
  切り替えは研究 REF_BATTLE_AI_MORALE §Z・§AD〜§AF の式。btl_raidback（魔法の兵の部隊を狙う）も入れた。
- `battle_move_style.cpp`：作戦で動く部隊は自分で狙いを見直さない（原作は見直しのときだけ命令）。作戦3では兵が距離に関係なく追う。
- `battle_core.h`：`classic_ticks` を `rules.vt.frames_per_sec` で換算（以前は 1 秒＝100 コマ固定で、25 コマの作品は 4 倍速かった）。
  `army_review_frames` の既定を 320（仮）→ 200（原作 0x65C150。unit_keep_form が on なら 400）。
- `godot/battle_native_types.cpp`：舞台の vt に `army_tactics`・`army_battlemode`・`army_mode_coe`・`army_chargemode`・`army_attackmode`・`army_raidback` を書けるように。
- 文書：docs/classic-adjustable-rules.md、docs/battle-code-map.md、scripts/move_styles.gd のコメント。

## 照合値
- 既定（army_tactics 切・frames_per_sec 100）は今までと同じ計算。army_review_frames の既定変更は army_retreat を入れた舞台（迫真の移植）だけに効く。

## 試験
- C++：`bash core_tests/run_all.sh` 成功 13・失敗 1（classic_battle_test の召喚 1 件。変更前から同じ失敗）。新しい army_tactics_test 12 件成功。
- Godot 4.7.2（Linux、作り直した .so）：check_issue_1813_move_style 25/0、check_issue_1992_retreat 4/0、check_retreat_destinations 59/0、check_classic_frames_per_sec 5/0、check_classic_heal 7/0。
- 組み立て：`tools/build_native.sh prototypes/09_strategy`（scons、godot-cpp 4.5、mingw-w64 13 posix）。

## 残り
- ② 行き先に隊列の枠を作り、各兵が自分の速さで歩く進み方（次の PR）。
- 迫真の書き出し（作者 PC の tools/export_battle.py）に `army_tactics: true`・context の値・`army_review_frames: 400` を入れる。
- 作戦0の「回復中の兵がいる間は待つ」、作戦2の同じ距離の扱い、魔力を使う射撃を区分2に入れる所は省いた（仮）。

# 段階② 進み方（行き先に隊列の枠を作り、各兵が自分の速さで歩く）
- `battle_army_tactics.cpp` の `army_march`：軍の作戦の命令（`classic_issue`）の時に、狙いの位置に隊列の枠を作り、隊長も含めて兵それぞれに自分の枠までの道（A*）を引く。兵は自分の速さで歩く（以前は隊長が 0.85 倍で進み、兵は隊長の後ろに付いて行った）。
- 着いた後・追い終わった後は次の命令まで待つ。追い始めたら隊列の道を捨てる（原作 0x57D1D0）。組み直し（keep_form）の間は今までどおり隊長の所へ集まる。
- 枠の形は今の隊列（隊長が前・兵が後ろ）のまま。原作の列の数（√人数、breast_width）・並べ替え（troop_sort）は未対応（仮）。進み方の状態は途中保存に入れない（仮）。
- 試験：army_tactics_test に進み方 2 件（全員が狙いの近くの枠へ、速い兵が先に進む）。run_all 成功 13・失敗 1（変更前からの召喚 1 件）。Godot：check_issue_1813_move_style 25/0、check_issue_1992_retreat 4/0、check_classic_frames_per_sec 5/0、check_retreat_destinations 59/0。

### ② レビューの指摘への対応
- 保存から開き直した後に兵が止まり続ける：枠に着いた・追い終わった兵にだけ「待つ印」（march_waiting）を付け、印の無い兵は今までどおり隊列に付いて行くようにした。
- 道が見つからない兵が壁へ押し続ける：道が無ければその兵は枠へ歩かず、隊列に付いて行く。
- 組み直しの後に立ち尽くす：組み直しの始めに印を消すので、隊列へ戻る。
- 作戦 3 の射撃の兵が隊列の道を歩き続ける：1人で追い始めたら隊列の道を捨てる。
- 試験を追加（army_tactics_test）：着いたら待つ印が付き、その場で待つ／壁の向こうの枠へは歩かず隊列に付いて行く。
- 試験：core_tests 成功13・失敗1（召喚の既存の失敗のみ）。Godot：check_issue_1813_move_style 25/0、check_issue_1992_retreat 4/0、check_retreat_destinations 59/0、check_classic_frames_per_sec 5/0、check_classic_heal 7/0。

## ③ ふつうの戦闘の突撃（接敵したての先制）
- 解析：原作のふつうの戦闘の兵の更新（Unit_UpdateBattleFrame 0x57AA00）は、毎コマ隣の敵（+0x1E570）を確かめ、歩いてきた（+0x1868C > 0）兵が前のコマは隣に敵がいなかったのに今いるなら「先制」の印を立てる（0x57AD56〜0x57AEAD）。近接型（区分 +0x1A4 = 0）はいつも、ほかの区分は sword の技を持ち（+0x134）R(0,100) < brave（+0x18600、0x585430 で読む、既定 50）のときだけ。行動のゲージがまだの間にこの印が立つと、0x57BBA0 が技の一覧から special なしの sword を探して即座に出す。人が動かす兵（0x571A40 が真）は、選んでいる技が sword のとき。
- 突撃の技（func charge）のふつうの戦闘側は 0x57E1D0（Unit_ExecuteActionRoute、呼び出し元は 0x57AECA だけ）。条件・溜めの減り方は簡易戦闘の 0x546A30 と同じ形（溜めの消費は h = max(1, height)）。違いは技を vf+0x80 で1回出すこと（+0x254 の倍率付き）と、即時ダメージの対象が +0x1E570 であること。Ex の突撃は今回は変えていない（残り）。
- 組み込み：`rules.vt.first_strike`（既定 on）、兵種の `brave`（unit_stats.gd → VtStats.brave）、`battle_classic.cpp` の `classic_first_check`・`classic_first_fire`、`battle_unit.cpp` の呼び出し（突撃より前に印を決め、行動の回でない刻みに出す）。歩数は原作式の技の兵すべてで数えるようにした（以前は突撃の技を持つ兵だけ）。
- 試験：新しい first_strike_test 8件成功。core_tests 成功14・失敗1（召喚の既存の失敗のみ）。Godot の check_classic_* ・check_vt* ・check_issue_1813_move_style は全部成功。
- レビューの指摘への対応：先制はゲージだけを飛ばし、魔力・必殺技の回数・delay/gun_delay の待ち・台本の許可はふだんどおり見る。前の刻みを見ていない兵（開き直した直後、classic_latch = −2）は先制しない。吹き飛ばされている間は歩数を1刻みに1減らす（原作は1コマに1）。止まっている間は原作も歩数を変えないので、歩いた後に立ち止まった兵は「歩いてきた」ままになる（原作どおり）。first_strike_test は13件成功。
- 乱数：CPU の近接型でない兵が新しく隣の敵に出会うたびに R(0,100) を1回引く（原作どおり）。既定で入るので、新方式の戦闘の乱数の並びは変わる（決定性は目標にしない方針のため、そのまま）。

## ④ 隊列の列の数と並べ方
- 解析：原作 0x5699C0（研究 REF_SIMPLE_BATTLE_ENGINE §22.5・REF_BATTLE_AI_MORALE §AH に既出の式を疑似コードで確かめた）。列の数は隊列の種類 +0x30 で 1＝min(人数, breast_width)、2＝trunc(0.5 + 0.66 × ⌈√人数⌉)、それ以外＝⌈√人数⌉。1 列目が行き先の点、次の列は後ろへ。列の中は 0, +32, −32, +64… の順。残りが列の数より少なく空きが奇数なら 16 からずらす。cram でなければ間は半径から。
- 組み込み：`army_form_offsets`・`army_form_columns`（battle_army_tactics.cpp）。軍の作戦の進み方の枠はこの並べ方になった（以前は今の隊列の形のまま）。隊列の種類と troop_sort は Ex に欄が無いので、いつも ⌈√人数⌉・部隊の兵の順（隊長が前の真ん中）。
- 作戦0：0x449730 は最初のコマに見直すので、回復中の兵がいない開戦時は原作も最初のコマで作戦1か2へ移る。Ex の今の動きで合っているため変更なし（研究リポ PR 166）。
- 試験：army_tactics_test に3件追加、core_tests 成功14・失敗1（召喚の既存の失敗のみ）。Godot の check_issue_1813_move_style 25/0、check_issue_1992_retreat 4/0、check_retreat_destinations 59/0、check_classic_frames_per_sec 5/0、check_classic_heal 7/0、check_classic_melee_approach 5/0。

## ⑤ cavalry_range（騎兵などが敵との距離を保つ動き）
- 解析：研究 REF_BATTLE_AI_MORALE §W・§AG、REF_SIMPLE_BATTLE_ENGINE §2・§5.7・§22.5。原作は行動の回（止まっていて1歩の途中でないとき）に 0x57DD10 を呼ぶ。入口は cavalry_range（Unit +0x198）≠ 0、保持目標 +0x1E580 あり、軍の印 +0xAA ＝ 0、近接ラッチ +0x1E570 なし。被弾の残り +0x1E55C ≤ 0 で距離 > cavalry_range なら道・追う先・下がる先を消す（立ち止まる）。距離 ≤ cavalry_range（等号も）か、残り > 0 なら、狙いから離れる向きへ escape_run × 2 の所（地図の端から 100px より内側のときだけ）を下がる先にし、道と追う先を消す。部隊の命令の回（0x5769B0 → 0x57DEE0）は距離 ≤ cavalry_range + 100 なら隊列の道を消す。被弾して生き残ると残りを 144 +（前の残り mod 8）コマにし、+0x1A8 に足す。残りは毎コマ 1 減る。
- 軍の印（0x44A260 → +0xAA）：作戦 3、今の戦力 ÷ 最初の戦力 ≤ 0.4、c（cavalry_range の兵の割合）・h（それ以外の兵の体力の割合）・F（+0x1A8 の平均 > 2、倒れた部隊の兵は 10000）による表、敵の X（近接）・Y（それ以外）の両方がいること、F のときの X の戦力・人数と X/Y の比、のどれかで「使わない」。
- 組み込み：兵種の欄 `cavalry_range`（px、原作の単位のまま。escape_range と同じく ÷32 でマス）、決まり `rules.vt.cavalry_range`（既定 on）。`battle_move_style.cpp` の `classic_cavalry`（行動の回＝Ex では敵を探した刻みの `classic_decide` から）、`cavalry_order`（`classic_issue` の始め）、`cavalry_hurt`（`attack` と原作式の技の当たり）、`update_army_cavalry`（army_review_frames ごと、軍の作戦の見直しの後）。立ち止まりは兵の印 `cav_stop`（次の部隊の命令まで。原作の「道を消す」）。CPU が動かし、manual・hold でない、動き方 classic の部隊だけ。
- 決めたこと（仮）：
  - 原作は1歩（32px）の途中では判断しないので、命令で歩き出した兵は1マス歩くまで（歩けないときも 2 秒まで）判断しない（`cav_walk`）。これが無いと、Ex では命令の刻みと敵を探す刻みが重なって一歩も進めなかった。
  - 下がる先が地図の端に近く不成立のときは、ふつうの追う・下がるの決め方に戻す。
  - 軍の作戦を使わない戦場（army_tactics が切）と作戦 0 は、軍の印の表を作戦 1 の行で見る。
  - +0xA9（開始時の cavalry_range 保有者による初期化）は「生きている cavalry_range の兵がいない陣営は使わない」で代えた。
  - 最初の戦力（+0xAC）は最初の見直しで記録。軍の印と最初の戦力は途中保存に入れない（軍の作戦と同じ。開き直した後は次の見直しまで「使わない」＝ふつうに戦う）。
  - 兵の `cav_stop`・`hit_frames`（コマ）・`engage`・`cav_walk` は途中保存の版35の欄（`UnitMoveState`）に足した（版は上げない。版35の古い途中保存は読めない＝作者の方針 2026-12-13 どおり）。
  - 軍の作戦を使わない戦場の Ex の隊列は「隊長が止まると兵も止まる」ので、隊長が cavalry_range の兵だと部隊ごと止まる（原作は兵ごと）。
- 未確認：戦場 +0x1EED40 と管理者 +0x18 の組み合わせ（攻城戦の守り側の印と見られる。Ex は野戦として 0 扱い）、追跡ポインタ +0x186BC の種類 2・種類 1 で定義 +0xE8 ＝ 0 の別の分岐、不成立時の「先頭の技が func 1 か +0x26D ≠ 0 なら下がる先を消す」分岐の細部、X の「区分 1 で UnitDef +0xE8 ≠ 0」（Ex は近接だけを X にした）、G +0x1EF244 の分岐（敵の平均体力 0.9 未満で使わない。入れていない）、+0x1A8 を探す回に「= 1」にするか（資料どおり = 1 にした）、全員が cavalry_range の兵の場合。
- 書き出し（作者 PC の export_battle.py、別作業）：dat の `cavalry_range` は、兵種の定義の辞書に同じ名前 `cavalry_range`（数、px のまま）で入れれば使われる。class と unit の継承は書き出し側で解決する（研究 §AI の字句集計では unit の直接指定 1・同型の親から 13）。
- 試験：新しい core_tests/cavalry_range_test 25件成功（遠ければ立ち止まる・近ければ escape_run×2 下がる・等号は下がる・被弾の残り 144〜151 と中の下がり・端では下がらない・命令の回の +100・1マス歩くまで止まらない・manual／人の陣営／決まり off で無効・軍の印・動かして敵の手前 7.4 マスで止まる（切れば 0.7 マスまで寄る）・途中保存の往復）。run_all 成功 15・失敗 1（召喚の既存の失敗のみ）。Godot：check_classic_* 全部・check_issue_1813_move_style・check_determinism・check_switch・check_strategy・check_move_types・check_climb・check_effects・check_terrain_effects を回し、照合値は全部変わらず、leaked・resources still in use・SCRIPT ERROR なし。check_classic_pair_next の「黒の加算」1件は変更前の .so でも同じく失敗（既存）。
- 独立レビューの指摘を直した点（⑤）：
  - 最初の自軍の戦力 `army_cav_base`（4陣営分）を途中保存に入れた（版35の末尾に足しただけ、版は上げない）。`army_cav_off` は入れない（次の見直しで決め直す。仮のまま）。
  - 古い版35の保存（`UnitMoveState` の4欄・`army_cav_base` が無い形）は、読む量が足りず読み込みの「残りバイトの検査」で失敗する（落ちない）。試験で、末尾の確かめ値を付け直した短い保存が「読めない」になることを確認。
  - 軍の印が「使わない」に変わったあと `cav_stop` が残る件：`move_classic` で `cavalry_applies` が偽なら `cav_stop` を消してふつうに動く。
  - `cavalry_hurt` は `cavalry_range` の無い兵にも `hit_frames`・`engage` を足す（軍の印の「戦いが始まった」判定に全員分が要るため）。コメントに明記。
  - 試験を追加（cavalry_range_test 45件成功）：`cav_walk` が歩けなくても 2 秒で消える、軍の印の境目（0.4・c＝0.6・比 0.5／3.5 の両端と外側）、被弾の余り（前の残りが非0）、下がった後に寄り直さない、途中保存の往復に `cav_walk`・`army_cav_base`。

## ⑥ 回復役（治療・回復・能力強化の支援をする兵）
- 解析：研究 REF_BATTLE_AI_MORALE §N・§O・§P・§Q（0x57F570・0x599330〜0x599580・0x57FC90・0x44A800）、§AD・§AE（作戦 1・2 の初めに 0x44A800）、REF_SIMPLE_BATTLE_ENGINE §48.9（状態治療の候補は値 ≤ 0、需要は < 0）。
- Ex の今の動きと原作の差（「入れた」は rules.vt.classic_support_ai が on のときだけ。off は前のまま）：

| 項目 | 前の Ex | 原作 | 扱い |
|---|---|---|---|
| 体力の回復（1人）の並べ方 | 失った量の多い順、同じなら近い順 | 体力の割合の低い順、同じなら近い順（0x598FF0） | 入れた |
| 体力の回復の候補 | 体力 < 最大 | 体力 < 最大 かつ 戻せる残り +0xD8 > 0（0x599330、heal_max） | 入れた（残りは吸血と同じ式 `classic_heal_room`） |
| 体力の回復の random_space_min | 見ない | 下限以上・上限以下（両端含む） | 入れた |
| 魔力の回復（1人） | 体力の傷ついた人を選ぶ（魔力を見ない） | 魔力 < 最大、魔力の割合の低い順（0x599060・0x599360） | 入れた（最大魔力 0 の兵は外す。原作の 0 除算は未確認） |
| 状態の治療（1人） | 値 ≤ 0 の、届く中でいちばん近い人 | 値 ≤ 0 の近い順、5人以上なら先頭4人を混ぜ、その後で距離を見る | 入れた（混ぜる所） |
| 先頭4人を混ぜる | 能力強化だけ | 比べ方のある全ての種類（体力・魔力・能力・状態・all） | 入れた |
| 能力強化 | 今の値の大きい順、混ぜる、届く最初 | 同じ | 前から同じ（off でも同じ） |
| 全体の回復（allfunc）の距離 | 体力：下限「より遠い」か自分 | 両端を含む（0x57FC90） | 入れた（体力・魔力。状態・能力は前から両端を含む） |
| 全体の回復の候補の絞り | 体力：体力 < 最大 | 属性の絞りを通すかは資料に無い | 未確認（前のまま。体力の全体は heal_max を見ない） |
| 位置で選ぶ枝（0x57F728、±32 の四角） | 無い | 指定位置の兵が候補にいればそれを使う | 未確認（使われ方が不明。入れない） |
| 幻惑で見送る（0x547CB3 など） | 無い | 簡易戦闘で、候補ありのあと乱数で見送る | 対象外（簡易戦闘） |
| 軍の治療役の割り当て（0x44A800） | 無い | 需要（体力 < 0.5 の人数 × 2、7状態 < 0 の人数）を石化・麻痺・混乱・恐怖・沈黙・毒・幻覚・体力の順に、all の兵を先に、その種類の兵を需要まで割り当て、0x577A20 にモード3で渡す | 計算だけ入れた（`army_cure_plan`）。割り当てた兵の動き（モード3の使われ方）は未確認なので動きに使わない |
| btl_healer（配布 10） | 無い | モードの移り方に使うが、全体は残件（§R） | 未確認（入れない） |
| 人が操作する部隊 | ― | 1人を選ぶ処理（0x57F570）に AI だけの印は資料に無い。軍の割り当ては AI の作戦の中だけ | 指示どおり CPU の部隊だけに効かせた（人の部隊は前のまま） |

- 組み込み：決まり `rules.vt.classic_support_ai`（既定 on、Godot の vt 辞書の `classic_support_ai`）。`battle_classic.cpp` の `classic_support_applies`（動き方 classic、CPU が動かす陣営、manual でない）・`classic_support_pick`（並べる → 混ぜる → 届く最初）・`resolve_classic_heal` の分かれ道・`classic_choice_usable`（使えるかの見積もりも同じ候補に）。`battle_army_tactics.cpp` の `army_cure_plan`（需要と割り当ての計算だけ）。吸血の残りの式は `classic_heal_room` にまとめた（battle_damage.cpp も同じ関数を使う。結果は同じ）。
- 決めたこと（仮）：
  - 混ぜる乱数は Ex の乱数（rng、原作は rand15 % k）。候補が4人以下なら乱数を使わない。
  - range が 0 の技は「距離の上限なし」の Ex の決まりを残した（原作の Skill+0x290 = 0 の意味は確かめていない）。
  - 表に無い名前・add2 の並びの回復は前のまま（原作は比べ方なしで絞らない）。
  - 軍の割り当ては1回の計算の中で同じ兵を2度使わない。見直しをまたいだ持ち越し（M+0x178 の整理）は入れていない。動きに使っていないので途中保存にも入れない（途中保存は変えていない）。
- 書き出し（作者 PC の export_battle.py）：新しい欄は要らない。`heal_max` は前からの兵種の欄。今後 btl_healer を使うなら、rules の vt 辞書に `army_healer`（数、既定は原作の既定が分かるまで 10 を仮）の名前で入れるのがよい（軍の作戦の欄 `army_*` と同じ並び）。
- 試験：新しい core_tests/support_ai_test 29件成功（割合の低い順・off は失った量の順・同じ割合は近い順・heal_max の残り 0／正・候補なしなら使えない扱い・6人で先頭4人のどれか（混ざる）・4人以下は乱数を使わない・届かない先頭を飛ばす・random_space_min ちょうどは届く・状態 0 ちょうども候補で近い順・all・魔力の割合（off は前のまま）・能力強化は今の値の大きい人・全体の回復の両端（off は前のまま）・人の陣営／manual／動き方 ex で無効・軍の需要（0.5 ちょうど・0 ちょうどは数えない）と割り当ての順・人の陣営は割り当てない）。run_all 成功 16・失敗 1（classic_battle_test の召喚1件、既存）。Godot：check_determinism・check_switch・check_strategy・check_climb・check_effects・check_terrain_effects・check_move_types の照合値は全部変わらず、check_battle_checkpoint・check_classic_heal・check_classic_heal_stat・check_classic_multi_skill・check_classic_status・check_classic_special・check_classic_negative_mp・check_classic_mix・check_classic_skill・check_classic_type_skills・check_classic_summon・check_classic_yorozu 全部成功、leaked・resources still in use・SCRIPT ERROR なし。
- 未確認：割り当てた治療役の動き（0x577A20 のモード3）、M+0x178 の持ち越しと全解除、btl_healer の使い道、全体の回復で属性の絞りを通すか、位置で選ぶ枝 0x57F728、heal_max の丸めで 0 になる時の「今の体力を入れる」所（Ex は前からの式のまま）、最大体力・最大魔力 0 の時の原作の挙動、1人を選ぶ処理が原作で人の部隊にも効くか、原作を動かしての照合。
- 独立レビュー：まだ（この作業では reviewer を呼べなかった。取り込み前に必要）。
- 独立レビューの指摘の修正（⑥）：
  - 全体の体力の回復も、戻せる残り（heal_max）が 0 以下の人を候補から外す（決まりが on のとき。off は従来どおり）。classic_choice_usable・classic_support_pick と同じ判定にそろえた。
  - 魔力の候補（needs_mp）：rules.vt.enabled が off の古いデータでは魔力が常に 0 で全員「足りない」になるため、off のときは候補にしない（今までどおり魔力の技は選ばれない）。
  - コメント：army_cure_plan の体力の判定は p->stat <= STAT_HP（魔力回復・能力強化の技は体力の治療に数えない）。resolve_classic_heal の wounded は新しい経路では使わない（一番下の今までの処理だけ）。
  - 試験：support_ai_test に5件追加（全体の体力で heal_max 尽き・heal_max 負・状態の治療で候補6人の先頭4人・単体 all・全体の魔力回復）。support_ai_test 全成功、army_tactics_test 成功、classic_battle_test は既存の召喚1件のみ失敗。Godot：check_classic_heal・check_classic_heal_stat 成功、check_determinism（cb28a9fe94cc8b20）・check_switch（cff916ab0a8e1e91）の照合値は不変、check_strategy 成功、leaked・resources still in use・SCRIPT ERROR なし。

## ⑦ 突撃の駆け込み
ふつうの戦闘の突撃（原作 0x57E1D0）に合わせて、C++ の突撃（func charge）を作り直した。新しい決まり `rules.vt.charge_dash`（既定 on）。
- 撃つ条件は今までと同じ（溜め ≥ 技の height、目標が前）。待ち（ゲージ）の扱いも変えない。
- 溜めの減り：h＝max(1, height)。rush > 0 なら min(溜め, rush×h)−h、そうでなければ 0（今までは height の下限が 0）。rush は撃つ回数には使わない。
- 突撃の技そのものは弾として出さない。damage ≥ 0 で str があれば、目標へ当たりを1回すぐ与える（0x550E70。弾が当たったときと同じ処理を `ClassicRunner::hit_now` から呼ぶ。afterhit・afterdeath も働く）。
- 撃ち手が目標へ駆け込む（0x579290、slide と同じ仕組み）。距離＝目標までの距離 ×（slide≠0 なら slide×0.01、0 なら 1.0）。速さ・遅れ・slide_stamp は今の slide と同じ（slide_speed が無ければ 4px/コマ）。
- 次の部品（next の1つ目、無ければ next2 から乱数で1つ）：next_first があれば始めにすぐ、無ければ駆け込みのいちばん遠い所に着いた瞬間に出す。狙いは始めたときの目標の位置。予約は `ClassicSlide` の pending・pending_target・pending_aim（途中保存は版35の終わりに足した。版は上げない）。
- off にすると今までどおり（突撃の技を rush 回撃つ）。
- 迷って決めたこと：slide が負のときは向きを逆にして長さは絶対値（原作の符号の扱いは未確認）。滑りが道に塞がれたときも「遠い所に着いた」として次の部品を出す。
- 試験：`core_tests/charge_dash_test.cpp`（18 件。弾が出ない・すぐ当たる・str なしは当たらない・距離×slide%・next_first あり/なし・next なし・h＝1・off・途中保存）。`tests/check_issue_1929_classic_charge.gd` は「突撃の弾が出る」前提の既存の試験を off で回し、on の動き（弾が出ない・体力がすぐ減る・技が無ければ減らない）を足した。
