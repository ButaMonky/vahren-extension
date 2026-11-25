# TASK-042：地図をタブで複数開く

- BATCH-06 の 1 番目。報告書 `docs/codex/reports/YYYY-MM-DD_TASK-042.md`。Codex が書く試験 `tests/editor_map_tabs.gd`（最後に「地図のタブの試験：成功 N、失敗 0」）

```scope
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/map_doc.gd
allow: prototypes/09_strategy/scripts/editor/map_doc.gd.uid
allow: prototypes/09_strategy/scripts/editor/history.gd
allow: prototypes/09_strategy/tests/editor_map_tabs.gd
allow: prototypes/09_strategy/tests/editor_map_tabs.gd.uid
allow: prototypes/09_strategy/tests/*.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```
（`tests/*.gd` は BATCH-06.md の「ぶつかる行だけ直してよい」のため。新しい試験以外は、ぶつかる行だけ。）

## 1. 決まり
- 上の帯の下（モードのタブの上）に**地図のタブ**（TabBar、名前 `MapTabs`）。タブの名前は地図の名前（無ければファイル名、新規は「新しい地図」）。保存していない変更があれば名前の後に「＊」。
- 「開く」「新規」は、新しいタブで開く。同じファイルがもう開いていれば、そのタブに切り替える。タブの × で閉じる（保存していなければ「保存しますか」の確認。試験では確認を飛ばせる引数を用意してよい）。最後の 1 つは閉じられない（閉じると新しい空の地図にしてもよい）。
- タブごとに持つもの（`scripts/editor/map_doc.gd` の `MapDoc` にまとめる）：地図（BattleMap の中身＝ `to_dict()` で持ってよい）、ファイルのパス、元に戻す・やり直しの記録、保存していない印、カメラの位置と拡大、守り（mask）、選んでいる範囲、断面の線。**記録はタブごとに別**（A のタブで元に戻しても B は変わらない）。
- タブを切り替えたら、そのタブの状態をそっくり戻す（地図・カメラ・記録・守り）。モード・道具・ブラシ・表示の印・真上/斜めは**全部のタブで共通**（切り替えても変えない）。
- `editor_main.gd` に：`docs: Array`（MapDoc の並び）、`doc_i: int`、`func open_tab(path: String) -> int`、`func new_tab(w: int, h: int) -> int`、`func switch_tab(i: int) -> void`、`func close_tab(i: int, force := false) -> bool`。今の `map`・`history`・`current_path`・`dirty`・`mask` は「今のタブのもの」を指すようにする（今の試験が使っている名前はそのまま使えること）。
- Ctrl+Tab で次のタブ、Ctrl+Shift+Tab で前のタブ。

## 2. 試験で確かめること
1. 開いた直後はタブ 1 つ。`open_tab` で 2 つ目が開き、そのタブに切り替わる。同じパスをもう一度開くとタブは増えず、そのタブに切り替わる。
2. A（谷）と B（城）を開き、A で高さを変える → B に切り替えると B の地図は変わっていない → A に戻すと変更が残っている。
3. 記録がタブごと：A で 2 回編集、B で 1 回編集。B で元に戻すと B だけ戻り、A の記録の数は 2 のまま。
4. カメラの位置と守りが、タブごとに覚えられて戻る。
5. モード・道具・真上/斜めは、タブを切り替えても変わらない。
6. 保存していないタブの名前に「＊」。保存すると消える。
7. `close_tab(i)` で、保存していなければ閉じない（false）。`force` なら閉じる。最後の 1 つは閉じない（または空の地図になる。どちらにしたか報告書に）。
8. Ctrl+Tab・Ctrl+Shift+Tab の入力で切り替わる。
9. 今の試験（BATCH-04・05 を含む全部）が通る。ERROR・leaked が出ない。
