# TASK-125：遊べる演出（Flash 式）：ボタン・ラベルへのジャンプ・変数・Lua・結果を返す
- 元 Issue：#630（作者の方針：中身は Flash 式。動画としてもゲームとしても動く）、#624。
- 作者の方針：イベントの条件は Lua を直接書く前提。日本語で条件を組み立てる画面（ピッカー）は作らない。
- 前提：TASK-114（クリック待ち・ラベル・`cutscene_clock.gd`）・TASK-115（クリック待ちの間も動き続ける）・TASK-122（会話の窓）・TASK-124（親子とヌル）の取り込み後。`scenario_event.gd`・`scenario_event_editor.gd` はイベント側の作業（#600・#601 などで本体Codex が予約中）の後。
- 元：`prototypes-02-09`（TASK-124 の取り込み後）。決まりは今まで通り（#228 の流れ）。
- ファイルの場所：`scripts/`・`shaders/`・`data/`・`tests/` は `prototypes/09_strategy/` の中。`docs/` はリポジトリの直下。

## 今の作り（調べた結果）
- イベントの流れ（`scenario_event.gd`）：場面の種類は 演出（shot）・会話・選択肢（choice：ボタンの文字と value）・Lua条件（branch）・Lua変更（lua_effect）・戦闘・結末。Lua は安全な環境（`EVALUATE`）で、読む関数（`faction_id()`・`choice_value()`・`battle_result()`・`base_owner(id)`・`year()` など）と、Lua変更の時だけ世界を変える関数（`open_road` など）がある。
- 演出（shot）は時間で流れて終わるだけ。演出の中で選ぶ・ジャンプする・変数を持つ仕組みは無い。TASK-114 でクリック待ちとラベルの目印が入る。

## 1. データ
### 1-1. ボタン（どの物の帯にも付けられる）
```json
{"id": "btn_yes", "kind": "shape", "start": 2, "end": 9, "parent": "choice_group",
 "button": {
   "active": "wait",
   "hover":   {"scale": 1.08, "opacity": 1.0},
   "pressed": {"scale": 0.96},
   "disabled_look": {"opacity": 0.4},
   "enabled": "return var('gold') >= 100",
   "on_click": [
     {"do": "set", "var": "answer", "value": "yes"},
     {"do": "goto", "label": "はいの後"}
   ],
   "key": "1"
 }}
```
- `active`：`"wait"`（クリック待ちで止まっている間だけ押せる。既定）／`"always"`（再生中も押せる。Flash のボタンと同じ）。
- `hover`・`pressed`・`disabled_look`：マウスが乗った・押している・押せない時に、基本の項目（TASK-117）の値を上書きする（キーの値より優先。上書きしない項目はそのまま）。切り替わりは 0.08 秒でなめらかに。
- `enabled`：Lua の式（`return` で真偽を返す）。空なら押せる。押せるかは毎フレームではなく、クリック待ちに入った時とボタンを押した後に計算し直す。
- `on_click`：上から順に動かす動作の一覧（1-3）。
- `key`：キーボードの押しキー（`"1"`〜`"9"`・`"enter"`・`"space"` など、任意）。
- 当たり判定は TASK-123 と同じ（画面の四隅の四角形、透明な画素を除く）。重なったら手前のボタン。

### 1-2. 目印（TASK-114）に動作を付ける
```json
{"time": 6.0, "name": "ループ終わり", "kind": "label", "actions": [{"do": "goto", "label": "ループ始め"}]}
```
- 本線の時刻 t がその目印を通った時に `actions` を動かす（クリック待ちの目印なら、止まった時に動かす）。Flash の「コマに書いたスクリプト」と同じ。例：ここまで来たらラベルへ戻る＝クリックされるまで同じ所を繰り返す。

### 1-3. 動作の種類
| do | 項目 | 意味 |
|---|---|---|
| `goto` | `label` | 本線の時刻をそのラベルへ移して続ける（Flash の gotoAndPlay） |
| `goto_stop` | `label` | ラベルへ移して止まる（クリック待ちと同じ扱い。gotoAndStop） |
| `continue` | — | クリック待ちを解いて続ける |
| `set` | `var`・`value`（文字・数・真偽） | 演出の変数を変える |
| `lua` | `source` | Lua を動かす（2 章の環境） |
| `finish` | `result`（文字、任意） | 演出を終えて、結果をイベントの流れへ返す |
| `sound` | `source`・`volume` | 効果音を1回鳴らす（音の通り道は効果音） |
- 動作は同じフレームの中で上から順に動く。`goto`・`goto_stop`・`finish` の後の動作は動かさない。1回のクリックや目印で動く動作は 64 個まで、`goto` の連鎖（目印の動作が次の目印の goto を呼ぶ）は 1 フレームに 16 回まで（無限ループを防ぐ。超えたら止めてエディターに注意）。

### 1-4. 演出の変数
- `shot.vars`：初めの値（例 `{"answer": "", "count": 0}`）。演出の中だけの変数。イベントの流れの `context`（`choice_value()` などで読む値）は読むだけ。
- 演出を終える時、変数は結果と一緒にイベントへ返す（3 章）。

## 2. 演出の Lua の環境（`cutscene_lua.gd`、新規）
- 今の `scenario_event.gd` の `EVALUATE` と同じ作り方（安全な関数だけ、`LUA_SOURCE_LIMIT` も同じ）。読む関数は同じものを全部使える（`faction_id()`・`choice_value()`・`battle_result()`・`base_owner(id)`・`person_base(id)`・`year()`・`month()`・`season_id()` など）。
- 演出の Lua だけの関数：`var(name)`・`set_var(name, value)`・`goto(label)`・`goto_stop(label)`・`continue()`・`finish(result)`・`time()`（本線の時刻）・`elapsed()`（経過時間）・`clicked()`（押したボタンの id、目印の動作なら nil）。
- 世界を変える関数（`open_road` など）は**演出の Lua では使えない**（世界を変えるのはイベントの「Lua変更」の場面に限る。演出の途中で戻る・やり直すと二重にかかるのを防ぐため）。
- 書き間違いはゲームを止めない：その動作を飛ばし、エディターでは赤い注意（行番号つき）、遊ぶ側では何もしない。

## 3. 結果をイベントの流れへ返す
- 演出の場面に `outcomes`（結果ごとの次の場面）：
```json
{"id": "ask", "kind": "shot", "shot": {"...": "..."}, "next": "after_default",
 "outcomes": {"yes": "after_yes", "no": "after_no"}}
```
- `finish(result)` で終わったら `outcomes[result]` へ、無ければ `next` へ。時間で最後まで流れて終わったら `next` へ（今まで通り）。
- 結果と変数を、イベントの `context` に `shot_result`・`shot_vars` として入れる。イベントの Lua から `shot_result()`・`shot_var(name)` で読める（`EVALUATE` に足す）。
- イベントエディターの演出の場面の設定に「結果ごとの次の場面」の表（結果の文字 → 次の場面を選ぶ）。演出の中の `finish` の結果の文字を自動で並べて出す。

## 4. 時刻とセーブ（TASK-114 の State を広げる）
- `goto` で本線の時刻 t が戻る・飛ぶので、TASK-114 の「t までの待ち時間の合計から e を作り直す」（`elapsed_at`）は使えなくなる。State を次のように直す：
  - `entered: Dictionary`（帯の id → その帯に t が入った時の e）。t が帯の始まりを通った時と、`goto` で帯の中へ入った時に記録する。
  - TASK-115 の「クリック待ちの間も動き続ける」帯は、キーを読む時刻を `帯の始まり + (e − entered[帯])` にする（`elapsed_at` の代わり）。goto の無い演出では今までと同じ値になること。
  - `vars`・押せるボタンの状態・最後の `clicked` も State に入れる。`to_dict`／`from_dict` で途中セーブから同じに再開できる。
- 1回の `advance` で、通った目印の動作を時刻の順に動かす（1 フレームで複数の目印を通ったら順に）。

## 5. 画面
- **エディター（`cutscene_editor.gd`）**
  - 帯の設定に「ボタン」のまとまり（有効のチェック・押せる時・マウスが乗った／押した／押せない時の見た目の上書き（基本の項目の行）・押せる条件（Lua の入力欄）・キー・クリックした時の動作の一覧）。
  - 動作の一覧：行ごとに種類（goto・goto_stop・continue・set・lua・finish・sound）と項目。`goto` のラベルは演出のラベルから選ぶ一覧（参照を選ぶだけで、条件を組み立てる画面ではない）。`lua` は複数行のコードの入力欄（等幅の文字、行番号、書き間違いの注意）。並べ替え・削除・コピー。
  - 目印の設定（TASK-114 の欄）にも「通った時の動作」の一覧。
  - 演出の設定に「変数」の表（名前・初めの値）。
  - 「選択肢を作る」ボタン：文字を何行か入れると、ヌル（TASK-124）の下に、図形＋文字のボタンを行の数だけ縦に並べて作り、それぞれの `on_click` に `finish`（結果＝その行の番号か文字）を入れ、今の再生位置にクリック待ちを置く。作った後は普通の物として自由に直せる。
  - 下見：ボタンを押せる（下見の中で動作が動く）。動作の結果（goto・変数）は下見の中だけで、データは変えない。`finish` は下見の再生を止めて「結果：yes」と出す。
  - 時間軸：動作のある目印に小さな印、ボタンのある段に印。
- **遊ぶ側（`scenario_event_view.gd`）**：ボタンのマウス・クリック・キー。クリック待ちで押せるボタンがある時は、画面のクリック（TASK-114）でクリック待ちを解かない（ボタンを押すまで待つ）。押せるボタンが無ければ今まで通り。
- 言葉の表（`terms.json`）：`button`（AviUtl に無い。ボタン／AE に無い）、`action.goto`（ラベルへジャンプ）、`action.goto_stop`（ラベルへジャンプして止まる）、`action.finish`（演出を終える）、`vars`（変数）など。

## さわってよいファイル
- 新規：`scripts/strategy/cutscene_lua.gd`（`.uid` も）
- `scripts/strategy/cutscene_sample.gd`（`button`・目印の `actions`・`vars`・検査、ボタンの見た目の上書き）
- `scripts/strategy/cutscene_clock.gd`（4 章）・`scripts/strategy/cutscene_motion.gd`（`entered` を使う読み方）
- `scripts/strategy/cutscene_canvas.gd`（ボタンの見た目の上書きを描く）
- `scripts/strategy/cutscene_editor.gd`・`scripts/strategy/cutscene_object_guide.gd`（5 章）
- `scripts/strategy/scenario_event.gd`（`outcomes`・`shot_result()`・`shot_var()`）・`scripts/strategy/scenario_event_editor.gd`（結果ごとの次の場面）・`scripts/strategy/scenario_event_view.gd`（ボタンの操作）
- `data/system/terms.json`（言葉を足すだけ）、見本の演出（「はい／いいえ」の選択肢と、クリックするまで炎が揺れ続けてボタンで先へ進む演出。絵は自作の簡単な物）
- 試験（新規）：`tests/check_cutscene_actions.gd`、`tests/check_cutscene_lua.gd`、`tests/check_event_shot_outcomes.gd`、`tests/editor_cutscene_buttons.gd`
- `docs/editor-guide.md`（遊べる演出の作り方、Lua の関数の一覧）
- 報告書 `docs/codex/reports/YYYY-MM-DD_issue-624-interactive-cutscene.md`

さわらない：イベントの Lua の世界を変える関数（`open_road` など）の中身、戦闘。

## 合格の試験
1. `check_cutscene_actions.gd`（計算）
   - `goto`・`goto_stop`・`continue`・`set`・`finish` が順に動き、goto の後の動作は動かない。目印の動作は通った時に1回だけ（同じフレームで複数通ったら時刻の順）。
   - ループ（終わりの目印から始めのラベルへ goto）を、ボタンを押すまで続け、押したら先へ。goto の連鎖 17 回で止まり注意。
   - `entered` による「クリック待ちの間も動き続ける」帯：goto の無い演出は TASK-115 と同じ値。goto で戻っても、その帯の動きは途切れない（e で続く）。
   - State の to_dict／from_dict で、変数・時刻・entered が同じになり、同じ絵から再開。
2. `check_cutscene_lua.gd`
   - 読む関数・`var`・`set_var`・`goto`・`finish`・`time`・`elapsed`・`clicked` が使える。`open_road` など世界を変える関数・`io`・`os` は使えない（エラー）。書き間違いはその動作を飛ばして注意を返す。
3. `check_event_shot_outcomes.gd`
   - `finish("yes")` で `outcomes.yes` へ、無い結果と時間で終わった時は `next` へ。`shot_result()`・`shot_var()` がイベントの Lua で読める。途中セーブから再開しても同じ。
4. `editor_cutscene_buttons.gd`
   - ボタンの設定・動作の一覧・目印の動作・変数の表を作って保存・読み込み・Undo。
   - 「選択肢を作る」で、ヌルの下にボタンが並び、クリック待ちが置かれ、finish が入る。
   - 下見でボタンを押すと goto・変数が動き、データは変わらない。finish で「結果：…」。
   - マウスが乗った・押した・押せない時の見た目が変わる。`enabled` の Lua で押せなくなる。キーで押せる。
   - xvfb で見本の演出（選択肢）の画像を書き出し、報告書に貼る。
5. 今ある演出・イベントの試験がすべて通ること（本数）。

## 確認できないこと（報告書に書く）
- 実際の PC でのボタンの押し心地（見た目の切り替わりの速さ）。
