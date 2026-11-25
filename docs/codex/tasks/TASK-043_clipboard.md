# TASK-043：切り取り・写す・貼る（タブをまたいで）

- BATCH-06 の 2 番目。報告書 `docs/codex/reports/YYYY-MM-DD_TASK-043.md`。Codex が書く試験 `tests/editor_clipboard.gd`（最後に「切り取りと貼り付けの試験：成功 N、失敗 0」）

```scope
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/tool_select.gd
allow: prototypes/09_strategy/scripts/editor/clipboard.gd
allow: prototypes/09_strategy/scripts/editor/clipboard.gd.uid
allow: prototypes/09_strategy/tests/editor_clipboard.gd
allow: prototypes/09_strategy/tests/editor_clipboard.gd.uid
allow: prototypes/09_strategy/tests/*.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```

## 1. 決まり
- 土台は今の「範囲を選ぶ」道具（`tool_select.gd`。今ある写す・貼る・高さの補正などは残す。何があるかは `docs/codex/reports/ui-inventory.md`）。
- **クリップボードはエディターに 1 つ**（`scripts/editor/clipboard.gd`、`editor.clipboard`）。タブを切り替えても残る（谷で写して城に貼れる）。
- 写す中身：範囲の大きさ、各マスの地形・高さ・岸の形、範囲に**全部入っている**物（物の位置は範囲の左上からの相対）。
- **Ctrl+C 写す／Ctrl+X 切り取り／Ctrl+V 貼る**（範囲を選ぶ道具以外を選んでいても効く。範囲が無ければ何もしない）。切り取りは、範囲を「下の高さ」（今ある平らにする高さ、無ければ範囲のいちばん低い高さ）と今の地形の塗る地形で埋め、範囲の物を消す。1 つの記録。
- **貼る**：マウスの位置に下見（半透明の形）を出し、クリックで確定（1 つの記録「貼り付け」）。Esc でやめる。下見の間に：
  - **R** で 90 度回す、**H** で左右反転、**V** で上下反転（物の向きも合わせる。物に向きが無ければ位置だけ）
  - 貼る中身の切り替え（QuickBar のチェック）：地形／高さ／岸の形／物
  - 高さの混ぜ方（QuickBar の選択）：置き換え／足す（写したときのいちばん低い所を 0 として足す）／高い方／低い方
  - 高さを上下にずらす：**ホイール**で ±1（Shift+ホイールで ±6）。下見に今のずらしを出す。
- 貼った所が地図の外にはみ出す分は捨てる。守ったマスは変えない（`set_cell` を使う）。
- 試験で使える関数：`clipboard.copy(map, rect)`・`clipboard.rotated(times)`・`clipboard.flipped(h: bool, v: bool)`・`editor.paste_at(cell, options: Dictionary) -> int`（変えたマスの数）。

## 2. 試験で確かめること
1. 写す → 別のタブに切り替えて貼る → 地形・高さ・岸の形が同じ（相対位置で）。
2. 切り取りで元の範囲が埋まり、物が消え、1 回の元に戻すで戻る。
3. 回す 1 回で縦横が入れ替わり、(0,0) が右上へ（決めた向きを報告書に書き、それを確かめる）。4 回で元と同じ。左右・上下の反転。
4. 貼る中身の切り替え：「高さだけ」なら地形は変わらない。「物」を外すと物は増えない。
5. 混ぜ方 4 つ、ずらし（+3 なら全部 3 高い）。0〜255 に切り詰める。
6. はみ出す分を捨てる（地図の端に貼っても落ちない）。守ったマスは変わらない。
7. Ctrl+C・Ctrl+X・Ctrl+V・R・H・V・ホイール・Esc の入力で動く。
8. 貼り付けは 1 つの記録。元に戻すで全部戻る。
9. 今の試験が全部通る。ERROR・leaked が出ない。
