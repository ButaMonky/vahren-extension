# #1787 戦闘画面の小さい残り（左クリックの選択・相打ちの文言）

Claude Duet 担当。#1357 の順番5「小さい残り」。変更は `prototypes/09_strategy/scripts/main.gd` と新しい試験だけ。C++・照合値・保存の形は変えていない。

## 1. 左クリックの選択を `_world_of(...)` にそろえた
### 調べたこと（今まで本当にずれていたか）
- 1点クリック：`get_global_mouse_position()`（**マウスの今の位置**）で選んでいた。右クリックはイベントの位置（`mb.position`）を `_world_of` で直している。イベントが届いた時とカーソルの今の位置が違うと（入力のまとめ処理・試験の入力など）ずれる。試験で確かめると、拡大・スクロール中にイベントだけを流したとき何も選べなかった。
- 囲み選択：押した点（画面の位置）を**離した時のカメラ**で戦場の位置に直していた。ドラッグ中に WASD・中ドラッグでカメラが動くと、四角の始点が押した場所からずれる。右クリックは押した時に `_right_start_world` として戦場の位置を覚えている。
- → どちらも右クリックとそろっていなかったので直した。

### 直したこと
- 左ボタンを押した時に `_left_start_world = _world_of(mb.position)` を覚える（右クリックの `_right_start_world` と同じ）。
- 離した時：1点クリックは `_click_select(_world_of(mb.position), ...)`、囲みは `_box_select(_left_start_world, _world_of(mb.position), ...)`。
- `_box_select` は戦場の位置を2つ受け取る形にした（中で画面→戦場に直す処理を消した）。ほかに呼んでいる所はない。
- 画面に描く黄色い四角は、今までどおり画面の位置で描く（右クリックの矢印線と同じ）。ドラッグ中にカメラが動くと、描いた四角と実際に選ぶ範囲が少し違って見えることは残る（選ぶ範囲は押した場所から数える）。

## 2. 相打ちの文言
### 調べたこと
- 勝敗は C++（`battle_core.cpp` の `check_end`）で決まる。両軍が同じ刻みに全滅すると `winner = 2`（時間切れと同じ値・守り側の勝ち）になる。GDScript 側（`battle_sim.gd`・`battle_time.gd`）は値を受け取るだけ。
- 勝敗の値だけでは相打ちと時間切れを見分けられないが、`sim.alive_count(0)`・`sim.alive_count(1)` は C++ の `check_end` と同じ数え方（建物＝固定の物を除く）なので、**両方 0 なら相打ち**と読むだけで見分けられる。計算・`battle_sim.gd` には手を入れていない。

### 直したこと（main.gd だけ）
- `is_mutual_destruction(winner, 青の数, 赤の数)`：勝敗が 2 で両方 0 なら相打ち。
- `end_result_text(...)`：戦略から来た戦闘の決着の文言。相打ちは「相打ち　両軍が同時に全滅\n守り側の勝ち（攻め側は拠点を取れない）」。ふつうの時間切れ・勝ち・負けの文言は今までと同じ。
- `hud_state_text(...)`：上の帯。相打ちは「相打ち（守り側の勝ち）」。ほかは今までと同じ。
- 3つとも画面なしの試験から呼べるよう static にした。毎フレームの数え直しは、勝敗が 2 のときだけ行う。

### 変えていないもの
- 勝敗（守り側の勝ち）、戦略へ返す結果（`winner: "defend"`・`timeout: true`）、保存の形。
- 戦略画面の結果ダイアログ（`strategy_main.gd` の「時間切れ　防衛成功／攻め側は引き上げ」）。戦果の辞書には相打ちかどうかの印がなく、見分けるには戦果（保存にも入る）に欄を足す必要があるため、この Issue では触らない。必要なら別の相談にする。
- order_log の向き（この Issue の範囲外）。

## 試験
- 新規 `tests/check_issue_1787_battle_view_smalls.gd`（画面なし。実際の `InputEventMouseButton`/`InputEventMouseMotion` を戦闘画面の `_unhandled_input` に流す）：成功 28、失敗 0。
  - 最大拡大＋スクロールで、チップのクリック・Shift で追加・空き地で選択解除。
  - 囲みの途中でカメラを動かしても、押した時の戦場の点から数える。
  - 両軍の体力を同じ刻みで 0 にすると、勝敗は 2・戦果は守り側の勝ち＋timeout のまま、決着の文言と上の帯が「相打ち」。
  - 制限時間を縮めたふつうの時間切れでは、文言は今までどおり「時間切れ」。
  - 直す前の選択処理に戻すと 3 件失敗する（1点クリック2件・スクロール中の囲み1件）ことも確かめた。
- 回帰（画面なし）：check_battle_right_click_input 6/0、check_battle_terrain_pick 36/0、check_issue_1115_same_tick_timeout_resume 89/0、check_issue_1121_timeout_resume 100/0、check_returning_tide_field_timeout 36/0、check_battle_objectives_2 50/0、check_issue_1121_withdraw_resume 96/0、check_issue_1121_siege_withdraw_resume 152/0、check_returning_tide_siege_endings 171/0、check_returning_tide_defeat_withdraw 52/0、check_summon_options 55/0（成功/失敗）。
- 回帰（画面あり・xvfb）：editor_returning_tide_authored_endings 574/0、editor_escort_outcome 13/0、battle_cutscene_result 終了コード 0、editor_defender_manual_retreat 12/1（失敗は「空いている試験用のクイックセーブ枠を使う」で、環境のセーブ枠の問題。今回の変更と関係ない）。
- check_battle_timeout は読み込みの段階で失敗（`scenario_project_inspector.gd` に `_scene_links()` が無いという構文エラー）。今回触っていないファイルで、元からの失敗。
- 照合値は変わらない：check_strategy hash=9d4e0516a15f36f1、check_determinism CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20。
