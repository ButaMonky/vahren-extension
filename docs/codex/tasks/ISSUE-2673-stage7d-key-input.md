# #2673 段階7d：演出のスクリプトでキーボード・コントローラーを読む

親 Issue：#2673。段階7（`ISSUE-2673-stage7-mouse-input.md`）の順番3。7a（`input.mouse()` など）・7b（下見の「マウスを試す」）・7c（効果「マウスに合わせて動く」）は取り込み済み。
rikky_module の説明書・コードは再配布できないので、写さない・移植しない（同じ役目を自分で作る）。AviUtl2 の関数ではなく、こちら独自の機能。

**状態：9章の6点は、6点とも A に作者決定（2026-12-23）。以下の本文はその内容。**

担当・作業ブランチ・PR・競合確認は、渡す前に #228 に記録する。

```scope
allow: docs/codex/tasks/ISSUE-2673-stage7d-key-input.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_input.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_control.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_mouse.gd
allow: prototypes/09_strategy/tests/cutscene_script_s7_key_*.gd
allow: prototypes/09_strategy/tests/cutscene_script_s7_key_*.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/project.godot
deny: prototypes/09_strategy/scripts/bridge.gd
deny: prototypes/09_strategy/scripts/gimmick_view.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_choice_play.gd
deny: prototypes/09_strategy/tests/cutscene_script_s2_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s3_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s4_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s5_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s6_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s7_input_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s7_follow_*.gd
```

---

## 1. できるようになること

再生中にプレイヤーが押したキーやコントローラーを、「スクリプト制御」の文が読める。

```lua
-- 左右（矢印・十字ボタン・左スティック）を押している間、物をずらす
if input.key("left")  then obj.ox = -100 end
if input.key("right") then obj.ox =  100 end
```

```lua
-- Z キーを押した回数だけ、45度ずつ回る
obj.rz = input.presses("z") * 45
```

```lua
-- コントローラーのスティックを倒した方向へ、最大200ずらす
local sx, sy = input.stick()
obj.ox = sx * 200
obj.oy = sy * 200
```

## 2. 今のゲームのキー割り当て（調べた結果。2026-12-23）

- `project.godot` に独自の割り当て（InputMap＝「決定」などの名前とキーの対応表）は無い。使っているのは Godot の標準の `ui_accept`・`ui_up` などだけ。キーを変える設定画面も無い。
- Godot 4.7.2 の標準の割り当て（実際に動かして確かめた）：

| 名前 | キーボード | コントローラー |
|---|---|---|
| `ui_accept`（決定） | Enter・テンキーの Enter・Space | **なし** |
| `ui_cancel`（取消） | Esc | **なし** |
| `ui_up`/`down`/`left`/`right` | 矢印キー | 十字ボタン・左スティック |

- **今のゲームは、コントローラーだけでは話を進められない**（決定ボタンが割り当たっていない。演出の中の選択画面も、キーボードの出来事しか受けないので十字ボタンで動かない）。9章の5はこのため。割り当ての表と処理を読んで確かめたもので、実物のコントローラーでは未確認。
- 演出画面がほかに使うキー：Ctrl（押している間の既読送り）、Delete（窓を隠す）。戦略画面は Esc・Enter・F5・F9。

## 3. 用語

- **役割の名前**：「決定」「上」のように、何をするためのキーかで付けた名前（`"ok"`・`"up"`）。キーボードでもコントローラーでも同じ名前で読める。
- **キーの名前**：キーそのものの名前（`"z"`・`"space"`）。文字キーは「キーボード上の位置」で読む（配列が違っても、同じ場所のキーになる。日本語配列と英語配列の文字・数字の位置は同じ）。
- **写し**：1コマ分の入力を固めた辞書。同じコマの中では、どの文も同じ値を読む（7a と同じ）。
- **決まった値**：何も押していない・回数0・スティック 0, 0。入力が届かない場所（書き出し・小さい絵・戦闘中の演出）で返す。
- **遊び**（スティックの）：倒しが小さい間は 0 とする幅。指を置いただけで動かないようにする。

## 4. Lua から見える形

| 呼び方 | 返す値 |
|---|---|
| `local down, pressed, released = input.key(name)` | 今押している／このコマで押した／このコマで離した |
| `local count = input.presses(name)` | 演出の場面が始まってから押した回数 |
| `local x, y = input.stick(side)` | スティックの傾き。右が +x、下が +y、-1～1 |

- `name` を省くと `"ok"`。大文字でも小文字でもよい。下の表に無い名前・文字でない値は、全部「押していない」・0（誤りにしない）。
- `side` は `"left"`（省いた時も）か `"right"`。ほかの値は 0, 0。
- `"left"` は、`input.key` では左（矢印など）、`input.button` ではマウスの左ボタン。
- `pressed`・`released` はそのコマの間ずっと同じ値。数える時は `presses` を使う。
- 押しっぱなしの自動の繰り返し（OS のキーリピート）は、押した数に入れない。
- 同じ役割に複数の元がある時（Enter とコントローラーの両方など）は、どれか1つでも押していれば down。全部離した時に released。
- コントローラーが何台あっても区別しない（どれを押しても同じ）。つながっていなければ 0。
- 7a の `input.mouse()`・`button`・`clicks` は変えない。`require` の部品とテキストの `<?…?>` からも同じに読める。

### 4.1 名前の表

役割の名前（キーボードとコントローラーの両方）：

| 名前 | キーボード | コントローラー |
|---|---|---|
| `"ok"` | Enter・テンキーの Enter・Space | 下のボタン（Xbox の A、PlayStation の ×） |
| `"cancel"` | Esc | 右のボタン（Xbox の B、PlayStation の ○） |
| `"up"` `"down"` `"left"` `"right"` | 矢印キー | 十字ボタン・左スティック（半分より大きく倒した時） |

コントローラーだけの名前：`"pad_x"`（左のボタン）・`"pad_y"`（上のボタン）・`"pad_l"`・`"pad_r"`（肩のボタン）・`"pad_lt"`・`"pad_rt"`（引き金。半分より深く引いた時）・`"pad_start"`・`"pad_back"`。
`pad_x`・`pad_y` は Xbox の呼び方。任天堂のコントローラーは刻印が違うが、位置で決める。

キーボードだけの名前：`"a"`～`"z"`、`"0"`～`"9"`（上の段とテンキーは同じ扱い）、`"space"`・`"enter"`・`"shift"`・`"ctrl"`・`"tab"`・`"backspace"`。

- 1つのキーが役割とキーの両方の名前を持つことがある（Enter は `"ok"` と `"enter"`）。
- F1～F12・Alt・Delete などは読まない（ゲームや OS が使うため）。

## 5. 作り方

### 5.1 `cutscene_script_input.gd`（値の入れ物。画面の部品は持たない）

写しに2つの鍵を足す。鍵は文字（String）。`keys` は押したことがある名前だけを持つ（無い名前は Lua 側で「押していない」）。

```json
{"x": 0.0, "y": 0.0, "inside": false, "seen": false, "clock": 0.0, "buttons": {…7a のまま…},
 "keys": {"ok": {"down": true, "pressed": true, "released": false, "count": 1}},
 "sticks": {"left": {"x": 0.0, "y": 0.0}, "right": {"x": 0.0, "y": 0.0}}}
```

```gdscript
const STICK_DEADZONE := 0.2   # これ未満の傾きは 0, 0
const HALF := 0.5             # スティックを方向として読む・引き金を押したと読む境目

# 出来事 → 常に配列。中身は {"source": String, "names": Array[String], "down": bool}。
# 表に無い出来事・echo は空の配列。スティックの1回の動きは2件（逆向きの離しと押し）になる。
# 文字・数字のキーは physical_keycode（0 の時だけ keycode）。
static func key_change(event: InputEvent) -> Array

class Collector:
	func key_press(source: String, names: Array) -> Array   # 新しく押された名前を返す
	func key_swallow(source: String, names: Array) -> void  # 押していることだけ覚え、印・回数・down は立てない
	func key_release(source: String) -> void                # key_press していない元は何もしない
	func axis(device: int, index: int, value: float) -> void  # 軸の生の値。複数台の時は傾きの長さが最大の台を使う
	func release_keys() -> void                             # 全部離し、覚えた元を消し、スティックを 0 にする
```

- スティックの遊びはベクトルの長さ 0.2 未満（超えた分の値はそのまま、長さは 1 まで）。方向の名前は軸ごとに 0.5 より大きい時。右スティックは名前なし。
- `source` は元を区別する文字（例 `"key:4194309"`・`"pad0:b0"`・`"pad0:a1-"`）。左右の Shift・Ctrl は左右の位置を含める。覚えている元の `key_press` は何もしない（スティックの小さい揺れで押し直しにならない）。
- `take()` は `keys` の `pressed`・`released` も消す。
- `reset()`（場面の切り替え）は `keys` を空にする。覚えている元は残すので、押しっぱなしのキーは、一度離すまで押していない扱い（マウスのボタンと同じ）。スティックの値は残す（マウスの位置と同じ）。
- `leave()`（マウスが窓の外へ出た）は、**キーを離さない**。キーは窓が後ろに回った時・非表示の時に `release_keys()` する。

- `neutral()` にも `keys`・`sticks` を足す。Lua 側は、この2つの鍵が無い写しでも誤りにしない。

### 5.2 `cutscene_script_control.gd`

`make_input` に `key`・`presses`・`stick` を足す。ほかは変えない（`input` は予約名に入っている）。

### 5.3 ゲームの演出画面（`scenario_event_view.gd`）

ゲームの操作との分け方は 7a の決めごと5と同じ：**台本は見るだけ。今までどおりゲームも動く。ゲームの部品が使った分は届けない。**

| 場面 | 台本に届く？ | ゲームの動き |
|---|---|---|
| クリック待ちで決定 | 届く（回数も増える） | 今までどおり先へ進む |
| Ctrl・Esc・矢印・文字 | 届く | 今までどおり |
| 演出の中の選択画面が使った決定・上下左右（決めた後の待ちを含む） | 届かない（`key_swallow`） | 選ぶ |
| 会話の操作（オートなど）に選択の枠がある時の決定 | 届かない | その部品が動く |
| 「窓を隠す」を解く決定 | 届かない | 窓が戻る |
| 履歴を開いている間 | 届かない | 履歴を操作 |

- `_input` で集める。順は、(1) `key_change`（離した合図はここで処理）と「新しい元か」の確認 → (2) Action を選択画面と `_accept_dialogue_action()` に通す → (3) `key_press` か `key_swallow`。**出来事の消費は今より増やさない**（7d-3 を除く）。
- 「選択画面が使った」は `_choice_input` が true を返したこと（`cutscene_choice_play.gd` は変えない）。`_curtain` が真の間の押下は全部 `key_swallow`。その押下で場面・台詞が出し直された時も `key_swallow`（次の場面の回数は 0。マウスと同じ）。
- 場面の切り替え（`_show_current`）は今の `reset()` がそのまま効く。
- `release_keys()` は「窓を隠す（`hidden=true`）」と「履歴を開く」だけで呼ぶ。`_show_current` が毎回行う `_set_dialogue_hidden(false)` では呼ばない。
- `NOTIFICATION_WM_WINDOW_FOCUS_OUT`・`NOTIFICATION_APPLICATION_FOCUS_OUT` の両方で「後ろ」の印を立てて `release_keys()` し、両方の `FOCUS_IN` で下ろす。非表示の時も `release_keys()`。後ろに回っている間のコントローラーの出来事は無視する。`NOTIFICATION_WM_MOUSE_EXIT` はマウスだけ。
- 下見の窓（`preview=true`）でも同じに届ける。

### 5.4 コントローラーでも話を進める（7d-3。9章の5が A の場合）

- 演出画面の中だけで、コントローラーの下のボタンを「決定」、十字ボタン・左スティックを「上下左右」として扱う。`project.godot` は変えない。
- 作り方：`_input` の初めで、`key_press` が返す「新しく押された名前」が `ok`/`up`/`down`/`left`/`right` のコントローラーの出来事を、`InputEventAction`（`ui_accept` など、pressed=true）に置き換えて、今のキーボードと同じ道（選択画面 → 会話の操作の枠 → `_accept_dialogue_action`）に通す。スティックは倒した瞬間の1回だけ（カーソルが走り続けない）。
- 順序は 5.3 と同じ（`key_change` と「新しい元か」の確認 → Action を選択画面と `_accept_dialogue_action()` に通す → `key_press` か `key_swallow`）。
- コントローラーの下のボタン・十字ボタン・左スティックは演出画面で消費する（Godot の標準の十字ボタンで会話の操作の枠が動かないようにする）。**会話の操作のボタン（オート・履歴など）の枠は、コントローラーでは押せない。**
- 効く範囲：演出のクリック待ち・簡易会話・演出の中の選択画面。**物語の分岐のボタン・「次へ」「閉じる」・「演出を飛ばす」・履歴・戦略画面・戦闘は、この段ではコントローラーに対応しない**（別の作業）。

### 5.5 編集画面の下見（`cutscene_preview_mouse.gd`）

- 7b の切替の表示を「マウスとキーを試す」にする。部品の名前 `StoryMouseTry` は変えない。説明の文：「入の間は、下見でマウス・キー・コントローラーをスクリプトに渡します。物の選択や移動、キーでの編集はできません。」
- 入の間は `_input` で、4.1 の表にあるキーとコントローラーを集めて `set_input_as_handled()`（Space で再生が始まる、矢印で物がずれる、などを防ぐ）。
- 表にあるキーは echo（押しっぱなしの繰り返し）も消費する。離した合図は、修飾キーの有無に関係なく処理する。
- 別の窓に分けた時間軸などに選択の枠がある時は、キーが下見の窓に届かないので、台本には渡らない。
- 次は集めず、今までどおり編集側へ通す：Ctrl／Meta／Alt を押しながらの別のキー（保存・取り消し。Ctrl キーそのものは台本に届き、消費もしない）、表に無いキー、文字の入力欄（`LineEdit`・`TextEdit`）に選択の枠がある時。
- 切に戻す・別の場面を開く・窓が後ろに回る時は `release_keys()`。時刻0に戻した時は今の `reset()`。
- 一時停止中も、写しが変わった時は今の `_push` が描き直す。
- 切の間・「シーン再生」の窓以外の書き出しなどは、決まった値（7b と同じ）。

### 5.6 保存・記録

作品・場面・中断セーブの形は**何も変えない**。入力は記録しない。

## 6. 小段

| 小段 | 中身 | 作業ブランチ | 依存 | 触るファイル | 担当 |
|---|---|---|---|---|---|
| 7d-1 | 値・Lua・ゲームの演出画面 | `claude/2673-stage7d1-key-input` | 9章の作者の返事 | `cutscene_script_input.gd`、`cutscene_script_control.gd`、`scenario_event_view.gd`、`cutscene_script_s7_key_values.gd`、`cutscene_script_s7_key_game.gd` | implementer → test-runner → reviewer |
| 7d-2 | 下見で試す | `claude/2673-stage7d2-preview-key` | 7d-1 の PR | `cutscene_preview_mouse.gd`、`cutscene_script_s7_key_preview.gd` | implementer → test-runner → reviewer |
| 7d-3 | コントローラーでも話を進める（5 が A の時だけ） | `claude/2673-stage7d3-pad-advance` | 7d-1 の PR | `scenario_event_view.gd`、`cutscene_script_s7_key_pad.gd` | implementer → test-runner → reviewer |

7d-2 と 7d-3 は触るファイルが分かれるので、並べて渡してよい。

開いている PR との重なり（2026-12-23 に PR の変更ファイル一覧で確かめた。渡す前にもう一度確かめる）：上の表のファイルに重なる PR は無し。参考：触らないファイルのうち `cutscene_preview_row.gd` は #2493、`cutscene_canvas.gd` は #1477。

## 7. 合格試験

結果は成功と失敗の数で報告する。画素の試験は `cutscene_script_s7_input_values.gd`・`_game.gd` と同じ動かし方。Godot はコントローラーが無くても、出来事を作って流せる。

### 7d-1 `cutscene_script_s7_key_values.gd`

1. 写しを入れないと、`input.key("ok")` は false 3つ、`presses("ok")` は 0、`stick()` は 0, 0。
2. `ok` を押している写しで down・pressed・released = true・true・false、`presses` = 1。`input.key()` と `input.key("OK")` も同じ。
3. `input.key("f1")`・`input.key("abc")`・`input.key(1)` は false、`input.stick("middle")` は 0, 0（誤りにならない）。
4. `key_change`（常に配列。対象外は空の配列）：Enter → `ok` と `enter`、テンキーの Enter → 同じ、Space → `ok` と `space`、矢印の左 → `left`、上の段の 1 とテンキーの 1 → `1`、物理キー Z → `z`、コントローラーのボタン0 → `ok`、ボタン13 → `left`、左スティック x=-0.9 → `left`、引き金 0.8 → `pad_lt`、F1・echo → 空の配列。
5. `Collector`：Enter とコントローラーのボタン0を順に押すと `presses("ok")` は 1。片方を離しても down。両方離すと released。
6. 同じコマで押して離すと down=false・pressed=true・released=true。次の `take` は pressed=false・回数はそのまま。
7. 左スティックを -0.9 → -0.8 → -0.95 と動かしても `presses("left")` は 1。0.3 に戻すと released。0.1 では `stick()` が 0, 0。0.6 の時は x=0.6。
8. 押したまま `reset` → down=false・回数0。同じ元の押下は何もしない。離しても released は立たない。もう一度押すと回数1。
9. `key_swallow` した元は、down・pressed・回数が立たず、離しても released が立たない。
10. `leave()` はキーを離さない。`release_keys()` は全部離し、スティックを 0 にする。
11. 画素：40×40 の赤い四角に「右を押している間 `obj.ox = 200`」の文を付け、`right` の写しで舞台の (1160, 540) が赤、写し無しで (960, 540) が赤。
12. `require` の部品からも `input.key` が読める。描いた後の `ScriptInput.current()` は決まった値。

### 7d-1 `cutscene_script_s7_key_game.gd`（演出画面にキー・コントローラーの出来事を流す）

1. クリック待ち中に Z を押すと時刻は変わらず、次のコマで `presses("z")` が 1。
2. 同じ場面に続き（次の待ち）がある作品で、Space で今までどおり待ちが解け、次のコマで `presses("ok")` が 1・pressed。
3. 演出の中の選択画面で矢印と決定：カーソルと決定は今までどおり。`ok`・`down` の回数は増えない。
4. 会話の操作に選択の枠がある時の決定、「窓を隠す」を解く決定、履歴を開いている間のキー：回数が増えない。隠して戻した後に古い down が残らない。
5. 場面が切り替わった後の最初のコマで `presses` は 0。
6. 窓が後ろに回った通知の後は down=false・スティック 0。マウスが窓の外へ出た通知だけでは、押しているキーは down のまま。
7. echo の出来事では回数が増えない。
8. `changed` で出る保存用の辞書の鍵が、実装前と同じ。
9. （7d-3 の前）コントローラーの下のボタンで、話は進まない（今と同じ）。`presses("ok")` は増える。**7d-3 を入れる PR では、この項目を「進む」に書き換えてよい**（7d-3 の scope に `cutscene_script_s7_key_game.gd` を足す）。

10. 押したまま場面が切り替わった後も、スティックの値は残る。
11. 「窓を隠す」の間の Z は数えない（戻した後も古い down が残らない）。

回帰：`check_cutscene_choice_play.gd`・`check_cutscene_choice_resume_after_decide.gd`、段階1～7c の試験（`cutscene_script_s2_*`～`cutscene_script_s7_*`）が全部通る。

### 7d-2 `cutscene_script_s7_key_preview.gd`

1. 切の間は、右矢印を押しても下見の絵に `input.key("right")` が効かない。
2. 入の間、一時停止中に右矢印を押すと、赤い四角が (1160, 540) に出る。離すと戻る。
3. 入の間に Space を押しても再生が始まらない。矢印・文字キーで設定値・取り消し履歴・帯の選択が変わらない。
4. 入の間も、Ctrl+Z の取り消しは働く。文字の入力欄に打った字は入力欄に入り、回数が増えない。
5. 切に戻すと down が残らず、Space の再生がまた働く。
6. 入の間の書き出し用の描画は決まった値。
7. 入の間、echo の矢印が編集側に届かない（物がずれない）。

### 7d-3 `cutscene_script_s7_key_pad.gd`

1. コントローラーの下のボタンで、演出のクリック待ちと簡易会話が進む。
2. 演出の中の選択画面で、十字ボタンとスティックでカーソルが1回ずつ動き、下のボタンで決まる。スティックを倒し続けても走らない。
3. 進めた・選んだ時の `presses` の扱いが、キーボードと同じ（待ちは数える・選択画面は数えない）。
4. 右のボタン・左のボタンなどでは進まない。戦略画面の割り当て（`InputMap`）は増えていない。
5. 会話の操作のボタンがある画面で十字ボタン・左スティックを押しても、会話ボタンの枠が動かない。

## 8. やらないこと

- **文字の入力**（名前を打つ、日本語入力＝IME）。台本はキーを「押した・離した」で読むだけで、打った文字は受け取らない。
- キーの割り当てを変える設定画面、決定と取消の入れ替え、ホイール、振動、コントローラーの区別（1P・2P）、入力の記録と再生、戦闘中の演出・戦略画面の操作、押し続けた秒数。
- 効果（台本を書かない人向けの「キーで動く」）：必要になったら別の仕様書で相談する。

## 9. 作者の決定（6点とも A、2026-12-23）

| # | 質問 | A（おすすめ） | ほかの案 | A を勧める理由 |
|---|---|---|---|---|
| 1 | 台本はキーを何の名前で読む？ | 役割の名前（`ok`・`up` など）と、キーの名前（`z`・`space` など）の両方 | B：役割の名前だけ／C：キーの名前とボタン番号だけ | 役割ならキーボードとコントローラーで同じ台本になる。文字キーは遊びを足す時に要る |
| 2 | 決定はどのボタン？ | 固定：Enter・Space・下のボタン（取消は Esc・右のボタン） | B：右を決定にする（任天堂式）／C：プレイヤーが設定で変える | Xbox・PlayStation と同じで、Godot の標準の並び。C は設定画面が要るので後で足す |
| 3 | コントローラーはどこまで読める？ | 決定・取消・上下左右に加え、ほかのボタンとスティックの傾き | B：決定・取消・上下左右だけ／C：番号（1～24）で全部 | B はスティックで滑らかに動かせない。C の番号は機器で違い、分かりにくい |
| 4 | ゲームが使うキーを押した時は？ | マウスと同じ：台本は見るだけで、話も進む。選択画面などが使った分は届けない | B：台本が「使った」と言えば話を進めない／C：待ちの間は届けない | 7a で決めた「クリックの分け方」と揃う。今の遊び心地が変わらない |
| 5 | コントローラーでも話を進められるようにする？（今はできない） | 演出画面だけ対応する（待ち・会話・演出の中の選択画面） | B：台本が読むだけ（話はマウスかキーボードで進める）／C：ゲーム全体を対応させる | 台本がコントローラーを読めても、話が進まないと遊びにならない。C は大きいので別の作業 |
| 6 | 編集画面の下見ではどう試す？ | 「マウスを試す」を「マウスとキーを試す」にして、1つの切替で両方 | B：切替を2つに分ける／C：再生中は自動で渡す | ボタンが増えない。C は Space や矢印の編集操作とぶつかる |
