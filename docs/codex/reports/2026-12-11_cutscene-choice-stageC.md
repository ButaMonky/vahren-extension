# 演出の選択画面（帯 choice）段階C：3つの見た目（ふつう／カーソル／選んだ）と動き方

- 仕様：`docs/codex/tasks/CUTSCENE-CHOICE-SCREENS.md` 1章・3章・5章C。

## やったこと
- `cutscene_choice_play.gd`：`Motion`（項目ごとの見た目の移り変わり）を追加。変わる先の見た目の `easing`・`duration` で、今出ている値から目標へ進む。補間は既存の `keyframes.gd` の `ease_t`（linear / in / out / inout / step）。途中で目標が変わっても、そのときの値から続ける（跳ばない）。duration 0 は即座。
- `cutscene_canvas.gd`：`set_choice_state` が Motion を持ち、描画は `choice_look(track, index)` の値で行う。画面の更新（`_process`）で進み、試験用に `advance_choice(delta)` を公開。遊ぶ画面（`scenario_event_view.gd`）は既存の `set_choice_state` 呼び出しのまま、補間つきで動く。
- `cutscene_editor.gd`：
  - 右パネルに「見た目」タブ（ふつう・カーソル・選んだ）。位置（横・縦）・大きさ・角度・透明度・色・補間・時間（秒とフレーム）。
  - 下見：選択画面で止まっているあいだ、既定のカーソルを舞台に出す。待ちが終わると `preview_pick` が「選んだ」の見た目へ変わり、`selected.duration` 秒そのまま見せてから行き先へ飛ぶ。
- 飛ぶ時刻＝止まった時刻＋`selected.duration`は段階Bの遊ぶ画面で実装済み（`_choose_item`／`_tick_choice`）。下見も同じ決まりにそろえた。

## 試験
- `tests/check_cutscene_choice_looks.gd`：24件成功（0.05秒後が補間どおり、duration 0で即、途中で外して連続、selected.duration の待ち、補間名・時間の検査、画面の部品でのカーソル移動）。
- `tests/editor_cutscene_choice_looks.gd`：17件成功（タブ、各欄の編集、補間、秒↔フレーム、検査、元に戻す）。
- `tests/editor_cutscene_choice_play.gd`：下見の期待を「待ち後、選んだの秒数ののちに飛ぶ」へ更新（30件成功）。
- 既存の一括回帰は本文末尾（またはコミット報告）を参照。

## 残り・気づいたこと
- 「舞台でつかむと今のタブの x・y が動く」（object_guide）は未実装。項目ごとの手つかみは `cutscene_object_guide.gd`・ObjectGeometry に項目単位の対象を足す必要があり、別作業（段階C-2）にしたい。
- 下見のカーソルはまず既定の項目に置く（下見でカーソルを動かす操作は無い）。
- 下見中に見た目の欄を編集しても、止まっている間の動きは止まり直すまで反映されない（Motion は止まりの始めに作る）。
- 段階D（プリセット）は未着手。
