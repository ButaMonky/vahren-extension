# #1610 選んだ答えを条件に入れる（カットエディター側）

## やったこと
- 新規 `cutscene_choice_condition.gd`：`choices`・`comparison`・`insert_into` と、コピーのボタン。
- `cutscene_editor.gd`：項目の「値」の欄の隣に「この答えの条件をコピー」。
- 保存の形・下見・本番は変えていない。

## 試験（成功/失敗）
- 新規 check_cutscene_choice_condition 30/0、editor_cutscene_choice_condition 8/0
- 既存の選択画面の試験8本：check_cutscene_choice_band 21/0、check_cutscene_choice_play 25/0、check_cutscene_choice_looks 24/0、check_cutscene_choice_presets 53/0、editor_cutscene_choice_band 13/0、editor_cutscene_choice_play 30/0、editor_cutscene_choice_looks 18/0、editor_cutscene_choice_presets 9/0
- `tools/run_tests.ps1` の全部は回していない。操作画面の画像は付けていない。

## 仕様の読み方
- 「結果の名前か値が空なら押せない」は、「結果の名前」の欄が空（帯のIDで代わる場合）でも押せない、とした。
- `choices` の `title` は選択画面の見出し、`scene` は場面名（埋め込みの子は「場面／帯「子」」）。帯ごとに1行。
- `editor_scenes`（編集用の別シーン）と、`shot_ref` で参照した別のイベントの場面は集めない。

## 残り（イベントエディターの担当。済むまで #1610 は閉じない）
- `scenario_event_editor.gd` `_condition_editor` に「選んだ答えを入れる…」を足し、`choices` の一覧から `insert_into` を呼ぶ。
- 「条件を試す」に、選んだ答えの値を渡す欄を足す。

残り（レビューで分かったこと）：埋め込みの子の場面にある選択画面は、本番で答える機会がありません（以前からの作り）。子の帯の条件文は常に不成立になるので、イベントエディター側で一覧に入れるときに外すか、子でも答えられるようにするかを決めてください。
