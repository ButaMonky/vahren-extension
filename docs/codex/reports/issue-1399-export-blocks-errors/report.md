# #1399 作品の検査で誤りがあれば、配布の書き出しとゲーム登録を止める

## 決めた方針と理由
作者は就寝中で「おすすめで進めてよい」と許可済みのため、Issue に書いたおすすめの案で進めました。
- 作品の検査で「誤り」（error）が1つでもあれば、配布の書き出しを止める。「注意」（warning）では止めない。作業用の保存は止めない。
- 理由：検査は「確実なときだけ誤り、迷うときは注意」の方針で作っているので、誤りが残ったまま配ると遊ぶ人の画面で先へ進めない所が残ります。止める場所を1つの関数にまとめると、#1227・#1365 のように誤りの種類ごとに書き出し側へ足す必要がなくなります。

## 直したこと
- `scenario_project_inspector.gd`：`export_problem(data, asset_root)` を追加しました。検査の誤りの最初の文と「ほかにもN件。［作品の検査…］で一覧を見られます。」を返します。#1365 の個別の関数はこれに置き換えました。
- 入口は2つです。
  - 制作の［作品を書き出す…］（`strategy_map_editor.gd` の `_export_portable_folder`）
  - ゲーム登録の［書き出して登録］（`portable_game.gd` の `export_game`。どのシナリオで止まったかを文に入れます）
- 検査は `scenario_authoring.gd` を読み込むため、書き出し本体（`Document.export_portable`）ではなく、呼び出す側で使います（循環を避けるため）。
- 止めたときは、フォルダー・成功表示・登録のどれも作りません。

## 同梱の見本で見つかった誤りの扱い（検査を直した2点）
同梱の見本を検査したところ、遊べるのに「誤り」になっているものが2種類ありました。どちらも遊ぶ画面では問題なく扱えるので、「注意」に下げました。見本のデータは変えていません。
1. 所属勢力ではない勢力の拠点に置いた人材（例：見本「潮路の盟約」の併合）。拠点が存在しない場合は今までどおり誤りです。
2. 選択肢の場面の、文字が空の行。遊ぶ画面では空の行を出さない（#1223）ので、ほかに選べる行があれば遊べます。選べる行が1つもない場面は、今までどおり誤り（#1249）で止めます。

## 試験
- 新規 check_export_blocks_inspector_errors：59 成功・0 失敗（2種類以上の誤りで両方の入口が止まる、フォルダーなし、文に場面と件数、注意だけなら通る、直せば通る、同梱の見本はすべて誤り0件）。
- 関連：check_export_no_valid_choice 8、check_export_second_version 13、check_broken_cutscene_audio 26、check_portable_scenario 27、check_portable_game 33、check_portable_fortress_campaign 35、editor_registration_discard_confirm 28、check_no_valid_choice 18、editor_event_empty_choice 18、check_strategy_project_inspector 32、editor_project_check_severity 16、check_same_text_choices 31、editor_repair_draft_save 39、editor_returning_tide_authored_endings 574。すべて失敗0。
- check_game_catalog は 77/7 ですが、変更前の基準でも同じ7件が失敗します（作業用プロフィールに残った登録データの都合）。

## 変えていないもの
保存形式、イベントエディター（作者が作業中）、演出エディター、戦闘、#1227 の音声検査。
