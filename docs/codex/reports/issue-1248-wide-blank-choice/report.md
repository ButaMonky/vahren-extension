# #1248 全角空白だけの選択肢が、検査をすり抜けて空白ボタンになる

- 原因：「空」の判定が `strip_edges()` で、全角空白（U+3000）などを空白として扱わなかった。判定が作者画面・検査・遊ぶ画面の3か所にあった。
- 修正：scenario_event.gd に共通の `is_blank_label()` を置き、半角・全角の空白、タブ、改行、見えない空白だけの文字を空とみなす。3か所すべてがこれを使う。元の文字列と Lua 値は書き換えない。前後に空白があっても文字がある選択肢は有効のまま。
- 試験：editor_event_empty_choice に項目を追加（成功18、失敗0）。check_event_view_many_choices 11、check_event_view_click_wait 17、check_chapter_end_links 14（失敗0）。
