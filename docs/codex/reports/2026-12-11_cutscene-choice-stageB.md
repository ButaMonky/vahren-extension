# 演出の選択画面（帯 choice）段階B：止まって選ぶ・目印へ飛ぶ・結果

- 仕様：`docs/codex/tasks/CUTSCENE-CHOICE-SCREENS.md` 2章・5章B。確定済みの判断（止まってから選ぶ／結果は新設 `choice_result(name)` で `choice_value()` は不変／演出の後の分岐は Lua条件／項目上限24／種類名 `choice`）に従った。

## やったこと
- `cutscene_clock.gd`：`effective_stops` に choice 帯の止まり `{"time","kind":"stop","choice":帯id}`（時刻＝終わり−min(0.000001, 長さ×0.5)）。目印と 1/120 秒未満なら1回だけ止まり、名前などは目印、`choice` は選択が残る。`State.shift`・`State.choices` を追加し `to_dict`/`from_dict` に保存。`jump(state, stops, 時刻)`：t を目印へ、次の止まりは時刻≥t の最初の印、先の待ちは0、e は戻さず差を shift に残す。
- `cutscene_choice_play.gd`（新規）：初めのカーソル（default_index）、結果の名前（既定は帯id）、矢印キーで一番近い項目、点の当たり判定、選んだ見た目の秒数。
- `cutscene_canvas.gd`：カーソル項目は hover、決めた項目は selected の見た目で描く（段階Cの補間は未実装で即切り替え）。`choice_frame`／`choice_hit`／`set_choice_state` を追加。
- `scenario_event_view.gd`（遊ぶ画面）：choice の止まりで▼を隠し、画面クリック・オート・スキップでは解けない。上下左右＋Enter／マウスの移動・クリックで選ぶ。決めると結果を `State.choices` と `flow.context.choice_results` に記録し、履歴に「選んだ：〜」、`selected.duration` 秒止まったまま待ち、goto が空なら続き、あれば目印へ jump。保存（`shot_clock`）に shift・choices が入る。
- `scenario_event.gd`：Lua に `choice_result(name)`（無ければ nil）。引数は末尾に追加し既存の位置は不変。
- `cutscene_editor.gd`（下見）：choice の止まりは帯の `preview_wait` 秒待ち、触らなければ `preview_pick` を選んだことにして goto へ飛ぶ（再生ボタンで待ちを解いても同じ）。

## 試験
- `tests/check_cutscene_choice_play.gd`：25件成功（止まる時刻・同時刻で1回・goto空で続く・前後へ飛ぶ・e が減らない・to_dict→from_dict・Lua で読める・choice_value不変）。
- `tests/editor_cutscene_choice_play.gd`：27件成功（クリックで解けない・矢印＋Enter・マウス・オート／スキップで止まる・履歴・目印へ飛ぶ・結果の保存・分岐・下見の preview_pick）。
- 既存試験の回帰は下の一覧を参照。

## 気づいたこと・残り
- 履歴は内部（`_lines_read`）に入れた。履歴画面を開くホイール操作は、今は台詞のある演出（会話バー表示中）だけ。
- 「演出を飛ばす」ボタンは選択画面も飛ばせる（結果は付かない）。作者に確認したい。
- 結果は決めた時点で context に写している（仕様は演出の終わり）。途中保存でも失われないため。
- 項目の当たりは板の大きさ（板なしは文字数の目安）。段階C（見た目の補間・舞台でつかむ）、D（プリセット）は未着手。
