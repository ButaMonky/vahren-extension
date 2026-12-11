# Issue #1365 配布の書き出しで「選べる選択肢がない場面」を止める

## 何が問題だったか
選択肢の文字がすべて空白の場面があると、「作品の検査」は誤りとして知らせます（#1249）。しかし「作品を書き出す…」は止まらず、物語が先へ進めない配布版を作ってしまいました。

## 直したこと
- 書き出しの最初に、選べる選択肢のない選択場面があるかを調べるようにしました（scenario_project_inspector.gd の `no_valid_choice_problems`、strategy_map_editor.gd の `_export_portable_folder`）。
- あれば、書き出しだけを止めます。フォルダーも「書き出しました」の表示も作りません。
- 画面には、検査と同じ文で章・場面と直し方を出します。複数あれば「ほかにも N 件」と添えます。
- 作業用の保存と再読込は、これまでどおりできます。
- 文字のある行を1つ足せば、同じ操作で書き出せます。空行が混じるだけの場面は止めません。
- 同じ名前のフォルダーがあるときの連番（#1242）と、音声の検査（#1227）は変えていません。
- 古い配布物や古いセーブで物語を中断して戻る救済も、そのままです。
- 保存形式は変えていません。

## 調べたこと
検査の誤り全般で書き出しを止める仕組みはありません。書き出しは validate_assets・validate・validate_switch_maps を呼ぶだけで、音声は専用の検査で個別に止めています。今回は、この場面の検査だけを足しました。ほかの誤り（例：次章が見つからない）も書き出しを素通りする可能性があるので、別の Issue で扱います。

## 試験
- 新規 check_export_no_valid_choice：8 成功、0 失敗
- 既存の check_export_second_version 13、check_broken_cutscene_audio 26、check_portable_scenario 27、check_portable_game 33、check_no_valid_choice 18：すべて失敗0

## 変えたファイル
- scripts/strategy/scenario_project_inspector.gd
- scripts/strategy/strategy_map_editor.gd
- tests/check_export_no_valid_choice.gd（新規）

## 残り（独立レビューより）
- ゲーム登録の［書き出して登録］（portable_game.gd の export_game）は、この検査を通りません。検査の誤り全般で配布を止める方針とあわせて #1399 で扱います。
- 「古い配布物の救済はそのまま」は、今回その部分のコードを変えていないという意味です（試験では確かめていません）。
