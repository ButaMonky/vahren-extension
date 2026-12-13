# #1813 動き方の型（move_style）と、原作の動き classic

Claude Duet 担当。#1800 の残り（隊長が技の射程で止まり、部下が隊形のまま立ち尽くす）を、作者の決定（2026-12-13）どおり「原作の動きを解析して決める」「行動の決まりを後から切り替え・追加できる仕組みにする」で直した。

## 作ったもの（しくみ）
- **動き方の型** `move_style`：部隊・兵がどう敵へ向かうかの決まりをまとめて切り替える名前。今ある型は2つ。
  - `"ex"`：今の動き（既定）。何も変えていない（照合値はそのまま）。
  - `"classic"`：原作の動き（解析資料 REF_SIMPLE_BATTLE_ENGINE.md §22。静的解析だけで、実機での照合はまだ）。
- **書ける所**（強い順）：戦闘の設定の部隊の欄 `squads[].move_style` ＞ 隊長の兵種の欄 `move_style` ＞ 戦闘の設定 `move_style` ＞ `"ex"`。
  いちばん強い所に書いた名前が知らない名前なら、警告（日本語）を出して `"ex"` で動かす。作品の兵種の検査（scenario_authoring の `_validate_unit_defs`）でも問題として出す。
- **足しやすくする形**：
  - GDScript：`scripts/move_styles.gd` の表（名前 → 番号・画面の名前・短い説明）。指定の決め方（`resolve`）と検査（`stage_problems`・`unit_problem`）もここ。
  - C++：`enum MoveStyle`（battle_core.h）と、切り替えの場所2つ（兵＝`Battle::move_by_style` の `switch`、部隊＝`Battle::update_squad` の `switch`）。型ごとの調整値は `struct MoveStyleParams`（既定の値だけ。データから変えるのは後で）。
  - 型を足すとき：表に1行、enum に1つ、`move_by_style`（と必要なら部隊の `switch`）に関数を1つ。
- 型は**部隊ごと**に持つ（`Squad::mv.style`）。兵は自分の部隊の型で動く（同じ部隊の中で型が混ざらないようにした）。召喚でできた部隊は呼んだ人の部隊の型を受け継ぐ。

## §22 の写し方（classic）
原作の「部隊（Troop）」＝この戦闘の部隊、原作の「部隊の中心（一覧で最初の生きているユニット）」＝隊長（隊長が倒れると次の人が隊長になるので同じ）。原作の px は 1マス＝32px（原作式の技の `CLASSIC_PX` と同じ換算）、原作のコマは 1秒＝100コマとして刻みに直した。

| 決まり | 元（§22） | この戦闘での形 |
|---|---|---|
| 敵は戦場全体でいちばん近い相手（距離の上限なし） | 22.3 SearchTarget・22.6 | `nearest_enemy_field`。狙ってよい相手の決まり（建物・歩いて行けない所・狙われない状態・つなぐ範囲）は今の `nearest_enemy` と同じ関数（`enemy_candidate`）を使う。探す間隔は今と同じ `retarget_interval_ticks`（10刻み。新方式は行動の回ごと＝原作どおり） |
| 隊長は特別扱いしない（射程で止まる決まりは無い） | 22.1 | 隊長も兵と同じ決まりで動く。中心として部隊の行き先になるだけ |
| 技を使わない刻みは歩き続ける。隣に敵がいれば行動するまで歩かない | 22.3（gauge < bdr の分岐） | 届く敵がいて技を使った刻みだけ立ち止まる。届いていても技を使わなかった刻みは、隣（近接は届いていれば隣、射撃は隙間 `hand_px` 以内）でなければ歩く |
| CPU の部隊は中心の狙いの位置へ隊列ごと進む。新しい狙いは R(0,100) コマ待ってから命令。中心に道が無ければ待たない | 22.5（敵の陣営の命令 0x5690C0） | 部隊ごとに 100 コマ（1秒）ごとに中心の狙いを見直す。新しい狙いは戦闘の乱数で 0〜99 コマ待つ。同じ狙いなら今の位置へ出し直す（1マス以上動いていれば道を引き直す）。狙う敵がいなければ止まる |
| 近接の兵は attack_range 以内の敵を、隊列の残りの道が 64px（CPU）／32px（人）以下のとき1人で追う | 22.4（0x57D1D0、追うでないとき） | 同じ。残りの道＝隊長の道の残り＋自分の隊列の位置までの距離。追い始めたら原作では隊列の道を捨てるので、続けて追う間は残りの道を見ない。目標が attack_range より遠くなったら隊列へ戻る |
| 追う先の 32px 手前で止まる | 22.4（IdleMove） | **変えた**：兵の大きさと技の届く距離が原作と違い、32px 手前で止めると届かないまま止まることがあるので、技が届いた所で止まる |
| 射撃の兵は追わない。escape_range 以内なら目標から離れる向きへ escape_run 下がる。人の側は残りの道 32px 以下、CPU は escape_range 以下のときだけ | 22.4（0x57D680） | 同じ。下がる先の 32px 手前で止まり、次に決め直すまで待つ |
| keep_form の無い部隊は組み直さない。ある部隊は 100 反復ごとに、中心の近くにいる兵が半分未満なら組み直す | 22.5 | `keep_form`（部隊の欄 ＞ 隊長の兵種 ＞ 戦闘の欄、既定は切）。組み直しの間、中心は待ち、兵は追う・下がるをやめて隊列の位置へ戻る。まとまったら狙いへ進み直す。まとまりの広さ＝兵の直径の平均×列の数（人数の平方根の切り上げ）＋中心の直径 |
| wake_range：目標がこれより遠い間は動かない。一度近づいたら使わない | 22.4 | 兵種の欄 `wake_range`（px、既定 0＝使わない）。動かない間も届く敵には技を使う |
| 隣に敵がいる兵は歩かない | 22.3 latch | 上の「技を使わない刻み」の行のとおり |

ex と同じに残したもの：追従（order_follow）・つなぐ（召喚の leash）・人の命令（order_move・order_attack。CPU の陣営でも作戦の命令は manual になり classic の命令を出さない）・hold（その場を守る部隊は命令を出さない）・高低差で届かない相手へは歩いて寄らない。

## 調整値と既定（`MoveStyleParams::Classic`、途中保存に入れない）
| 名前 | 既定 | 出どころ |
|---|---|---|
| search_ticks | 0（＝`retarget_interval_ticks`、10刻み） | 今の間隔をそのまま使う（原作の unit_search_bdr の値は資料に無い） |
| order_frames | 100 コマ（30刻み） | §22.5 の 100 反復（敵の陣営の命令の間隔は未確認なので同じ値にした） |
| order_delay_frames | R(0, 100) コマ | §22.5 |
| chase_path_ai_px / chase_path_player_px | 64 / 32 | §22.4 |
| attack_range_px | −1 ＝ `engage_radius`×32（5マス＝160px） | 原作の既定（context の unit_attack_range）は資料に無いので、今の「近くの敵」の広さに合わせた（仮） |
| escape_range_px | 0（下がらない） | 原作の既定は資料に無い。兵種の欄で書く |
| escape_run_px | 64 | 兵種に escape_range だけ書いたときの既定（仮） |
| escape_stop_px | 32 | §22.4 IdleMove |
| hand_px | 10 | 射撃の兵の「隣」（原作の hand_range の既定は資料に無い。仮） |
| keep_form_frames / keep_form_ratio | 100 / 0.5 | §22.5 |

兵種の欄（原作の def と同じ名前、px）：`attack_range`・`escape_range`・`escape_run`・`wake_range`。数でなければ書いていない扱い。classic の部隊だけが使う。

## 未確認のまま（いちばん簡単な読み方にした・使わなかった）
- W +0x1EED40（戦闘の印）：far（守りの持ち場から離れすぎない判定）と、CPU の下がる条件に出てくる。**far は入れていない**。CPU の下がる条件は印が立っている読み方（残りの道 ≤ escape_range）にした。
- ユニット +0x18611・部隊 +0x40（物の範囲）：far の判定の一部。入れていない。
- 作戦の値 3（individual になる条件）：入れていない（individual＝命令 2・satellite・全体の自動・混乱・free_move なども今回は入れていない。CPU の部隊は classic の命令で動く）。
- 0x567EC0 の並べ方：隊列の並びは今の `formation`（番号の順）のまま。
- 敵の陣営が 0x5690C0 を呼ぶ間隔：100 コマにした。
- 各数値の実機での照合：まだ。

## 途中保存（F5）
- 部隊の型と状態（`SquadMoveState`：型・keep_form・狙い・待ち・見直しまでの刻み・組み直し中）、兵の状態（`UnitMoveState`：追う・下がる・下がる先・wake_range を越えた）を、C++ の途中保存の**版35の欄**に足した（版は上げない。作者の方針 2026-12-13）。
- ex だけで keep_form も無い戦闘は今までの版で書く（中身は変わらない）。classic の部隊か keep_form の部隊がある戦闘は版35で書く。版35の古い途中保存（原作式の技の戦闘）は読めなくなる（方針どおり）。
- 調整値と兵種の欄は途中保存に入れず、読み戻しのときに今の値を残す（ほかの型の欄と同じ）。
- GDScript 側（battle_sim の途中保存の表）は変えていない。

## 変えたファイル
- C++：`native/core/battle_core.h`・`battle_core.cpp`（型・切り替え・classic の関数は battle_core.cpp の終わり）、`battle_checkpoint.cpp`（版35の欄・検査・読み戻し）、`native/godot/battle_native.h`・`.cpp`（`set_squad_move_style`・`get_squad_move_style`・`get_unit_move_state`・`move_style_count`、兵種の欄の読み込み）。
- 作り直した：`bin/libbattle.linux.x86_64.so`・`bin/libbattle.windows.x86_64.dll`（本線 e7f3a72b を取り込んだ後のソースから。godot-cpp 4.5、`target=template_release`、`build_profile=tools/godot_cpp_build_profile.json`、Windows はこの作業環境の MinGW（GCC 13、msvcrt を使う版。本線の DLL は PC の UCRT 版で、#1800 と同じく使う実行時ライブラリが違う）。古いものを消してから作った）。SConstruct・third_party は変えていない。
- GDScript：`scripts/move_styles.gd`（新規）、`scripts/battle_sim.gd`（部隊を作る所・後から来る部隊で型を渡す、知らない名前の警告）、`scripts/strategy/scenario_authoring.gd`（作品の兵種の検査）。
- 作者向けの説明：`docs/classic-skill-guide.md` の「よくある疑問」に1行。
- 試験：`tests/check_issue_1813_move_style.gd`（新規）、`native/core_tests/move_style_test.cpp`（新規）。`check_issue_1800_hakushin_stuck.gd` は変えていない。

## 試験
- 新規 `tests/check_issue_1813_move_style.gd`（画面なし）：成功 25、失敗 0。
  - (a) 型を書かない戦闘の照合値が、この変更の前のライブラリ（72616acc）で記録した値 `tick=1200 winner=-1 hash=70dd9b19d1ab5c56` と同じ。`"ex"` と書いても同じ。
  - (b) #1800 の場面（射程 10 マスの隊長＋近接の兵4＋射撃の兵3、その場を守る敵6）：ex は今までどおり近接の兵が隊形のまま止まる（5秒以上動かず攻撃もしない回 30、近接 17、近接の兵の攻撃 0/4、敵の体力の減り 104）。classic は固まる兵が 0、近接の兵 4/4 が追って攻撃、射撃の兵 3/3 が近づかれて下がり、敵の体力の減り 810。新方式（"combat": "vt"）でも classic で固まる兵 0。classic も同じ種なら同じ照合値。
  - (c) 部隊 > 兵種 > 戦闘の強さ、知らない名前・文字でない値の日本語の問題、作品の兵種の検査、知らない名前の戦闘は ex で動く。
  - (d) classic の戦闘を 12 秒で途中保存し、別に作った同じ戦闘へ読み戻して 15 秒続けると、続けた戦闘と同じ位置・体力・照合値。
- C++ の単体試験 `native/core_tests/move_style_test.cpp`：全部合格（型の既定と範囲外、ex は射程で止まり状態を使わない、classic は遠い敵を狙い・近接が追い・敵に ex の2倍より多く当たる、escape の向き・書かなければ下がらない、版35で保存して読み戻すと同じ・ex は今の版、keep_form の組み直しと進み直し・無ければ組み直さない、wake_range、召喚した部隊が型を受け継ぐ）。ほかの C++ 単体試験 10 本も全部合格。
- 本線 e7f3a72b（#1815 の C++ の1行の直しを含む）を取り込み直して作り直した後にも、C++ の単体試験 11 本と、照合値・#1800・#1813・原作式の技（check_classic_*）・途中保存・巻き戻しの試験 27 本を回し直した：全部合格。
- 照合値は変わらない：check_strategy hash=9d4e0516a15f36f1、check_determinism CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20。
- 関係する回帰試験（画面なし。名前に move・path・formation・squad・battle・classic・checkpoint・rewind・objectives・siege・returning_tide・summon を含む check、照合値、check_save_additive、#1800・#1813、本線の check_classic_line）125 本：成功 121、失敗 4。失敗は前からのもの（check_battle_timeout、check_projectile_pattern_author_battle、check_returning_tide_f5・check_returning_tide_portable_f5。後の2本は本線 4077049b の別の作業コピーでも同じ NG＝試験専用の保存先・プロフィールの確かめ）。
- 画面ありの関係する試験（名前に battle・move・path・formation・squad・classic・checkpoint・rewind・objectives・siege・returning_tide を含む editor_ の試験）67 本：成功 57、失敗 10。editor_combined_battle_lua は前からの失敗（子の戦闘の処理）。8 本（editor_active_battle_save・editor_cutscene_camera_path・editor_harbor_field_and_siege・editor_harbor_portable_siege_resume・editor_map_test_battle_roster・editor_path_height_tool・editor_portable_play_save_paths・editor_returning_tide_cross_host）は本線 4077049b の別の作業コピーでも同じく失敗（保存枠・別プロフィール・子窓のクリック。動きとは関係しない）。editor_strategy_battle_event_facts は2本ずつ並べて回したときだけ「未使用の保存枠」で失敗し、1本だけで回すと成功 19、失敗 0（並べた試験と保存枠がぶつかったもの）。

## 作者に試してほしいこと
- 迫真戦記の移植（`stage=hakushin`）で、`data/stage_hakushin.json` のいちばん上の階層に `"move_style": "classic"` を1行足して起動する（`res://scenes/main.tscn -- stage=hakushin`）。部隊ごとに試すなら `squads` の1つに書く。
- 射撃の兵が近づかれて下がるのは、兵種に `escape_range`（下がり始める距離、px）を書いたときだけ（原作の既定値が資料に無いため、既定は下がらない）。原作のデータに `escape_range`・`escape_run` があれば、そのまま兵種に写せば使われる。
- 隊列の組み直しを試すなら `"keep_form": true`。
- 決めてほしいこと（後で）：既定を classic にするか。classic の部隊を画面（エディター）で選べるようにするか（今は JSON に書くだけ。後の作業）。戦略の戦闘（拠点・作品の設定）から型を選ぶ欄を足すか（今は作品の兵種の欄でだけ選べる）。
