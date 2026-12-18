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
