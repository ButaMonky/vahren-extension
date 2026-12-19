# #1174 限定候補：既存イベント一覧の直接往復で親の下見時刻を保つ

[起点更新とドラフトの扱い](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7839705626)。旧起点の実績は最新の実測ではありません。

担当は固定5番。[正式担当・4パス](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7836951364)。公式 `prototypes-02-09` `c8e975d8f200adcf203b868cee697126b951c0f7` 起点、独立枝 `dot/1174-author-reference-return-time`。仕様1枚を先行し、正式scopeと正常な実行枠の後、同一試験で実RED→最小差→実GREEN。元の#1174全体を閉じない。

## 旧実証と今回の目的

[旧の作者画面 12/0](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7539370143)：Windows Godot 4.7.2描画あり、52a4fd60。親では非施錠の外部参照帯を選んだ状態で再生線2.25秒。上部の既存イベント一覧で別イベントの共有演出を開き、同じ一覧で戻ると親は0.00秒になる。参照先の置換窓を取り消す対照では2.25秒と元選択を保持。「参照先を開く」新ボタンがない点や履歴の消失とは分離する。[#1174の別親・汚れ対照](https://github.com/ButaMonky/vahren-extension/issues/1174#issuecomment-7564466618) でも親1.50秒/2.40秒がそれぞれ0に戻り、未保存値と元ファイルは保持した。現3c90は Editor L129→L231–258/L607–657→Board L3012–3074 の他場面 `seek(0)` を静的確認。現基点で旧REDはまだ実行していない。

## 許す変更と守る契約

1. 既存上部イベント一覧の利用者操作だけ。非再生時の親Aで、選択中の非施錠・直接の共有参照帯（`kind=composition`、`shot_ref`、埋め込み `shot` なし）から、既存一覧で移動した**実際の開き先**が別イベントの参照先Bと同じ event ID / node ID / 同一作品の生辞書なら、Aの時刻を一時候補に保持する。イベント切替後に自動選択された場面が参照先でなければ対象外とし、別場面を自動で開かない。
2. Bから次の通常一覧移動でAへ直接戻り、現作品、B、A、元の帯IDと同じ参照、非施錠、同じ親生辞書が再照合できる場合だけ、通常の `select_event` の後で既存の編集用 `seek` を一回呼ぶ。Aの保存値は有限で現尺内。適格な後続入口を一度使ったら候補を消し、手動の別場面選択、別イベント、別作品、欠落・ID再使用/実体変化・無効時刻・不適格帯では従来表示。Bの素材や値を普通に編集しても、同じBのままなら往復を取り消さない。対象判定と一回限りの状態は `scenario_event_editor.gd` の既存イベント一覧ハンドラ周辺だけ。必要なら既存の場面一覧ハンドラで異場面選択時に一時候補を消すだけ。Board・一般 `select_event`/`select_node`/`_rebuild`・描画/時間基盤に変更しない。
3. 復元するのは親の時刻だけ。現在の選択・タイムライン設定と、新入場の自動再生なし、今の場面を越えてUndo/Redoしない契約を維持。旧の汚れ、編集値、共有の参照ID、保存/読込/フォーマット、本編・クリック待ち、埋込、別親の記憶、子の時刻同期、新ボタン、孫、#668一覧/#1189の親重ねは非対象。`editor_cutscene_history.gd` ce963004… L208–228 を無変更で保護。#1182は[#1577](https://github.com/ButaMonky/vahren-extension/pull/1577)で統合済。既存同名・取消・保存の挙動も保護。

## 同一試験の合格条件

隔離した通常Author UIを使い、上部OptionButtonの選択と `item_selected`、タイムラインの通常時刻入力の受領を毎回確認する（`select_event` の直呼びで代用しない。論理UI合成と物理クリック・画素は別）。公式 city_workshop を基底に、素材追加なし。親は先頭背景と非施錠外部参照の2帯、北/南は同じ表示名かつ同じ場面ID・別イベントID。親と子は既存UIの一操作で未保存値を作り、元保存ファイルは試験前後SHA照合。起動・構文・所有要件通過後に以下を採点する。

| 同じ入口・操作 | 旧の期待 | 新の期待 |
|---|---|---|
| 親の外部帯を選択、2.25秒→一覧で正しい子Bの実ID→直接親A、2フレーム後も確認 | 親時刻0.00。狙った不成立は `AUTHOR_REF_RETURN_KEEPS_PARENT_TIME` 一つ | 親時刻2.25。同じ親/参照、同じ非再生。操作で `edited` 増なし |
| 同名だが別IDの南、子の別場面を経由、通常の非参照帯または施錠元、初回訪問 | 親0.00、誤選択なし | 同じ。安定ID/実体の取り違え・意図しない次回再利用なし |
| 既存「参照先を選び直す…」→同名仮選択→通常取消、独立臨時作品の汚れ/保存の保護 | 親2.25・選択/参照/未保存値/ファイルSHAは不変、移動だけでUndoは増えず/別場面Undoなし | 同じ。試験で作った編集値は残り、移動前の履歴は復活しない |

同一試験バイトの旧REDは表の対象のみ失敗、到達と対照は全合格。新は全合格。現3c90の `editor_issue_1182_same_name_refs.gd` e882b5f0… の候補・確定・再読込と `editor_cutscene_history.gd` ce963004… を**変更せず**各1回（必要な正式別枠のみ）。壊れた起動・構文、未知子、未承認診断、別失敗、新しい仕事や外部入力の競合は即停止。公式基点・権限・実OS/EOF/生診断/所有0を確認するまで採用なし。通常CIだけでこのケースを合格にしない。

```scope
allow: docs/codex/tasks/ISSUE-1174-author-reference-return-time.md
allow: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
allow: prototypes/09_strategy/tests/check_author_external_reference_return_time.gd
allow: docs/codex/reports/2026-12-18_ISSUE-1174-author-reference-return-time.md
```
