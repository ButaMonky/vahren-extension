# #2673 段階7：演出のスクリプトでマウス（位置・ボタン）を読む

親 Issue：#2673。段階1〜6（AviUtl2 の関数の再現）の後の追加機能で、旧 AviUtl の有志プラグイン（rikky_module）を参考にする最初の段。作者の言葉（2026-12-22〜23）：「マウス座標の取得はかなり大きい」「AviUtl2 に採用されたものは、そちらでよい」。
AviUtl2 2.1.21a の Lua の説明書には、マウスやキーを読む関数は見当たらない。よって**ここから先は、こちら独自の機能**。rikky_module の説明書・コードは再配布できないので、写さない・移植しない（同じ役目を自分で作る）。

**状態：9章の10点は、すべて A に作者決定（2026-12-23）。**

担当・作業ブランチ・PR・競合確認は、渡す前に #228 に記録する。

```scope
allow: docs/codex/tasks/ISSUE-2673-stage7-mouse-input.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_input.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_input.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_control.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_mouse.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_mouse.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_row.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/cutscene_script_s7_*.gd
allow: prototypes/09_strategy/tests/cutscene_script_s7_*.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/scripts/gimmick_view.gd
deny: prototypes/09_strategy/scripts/bridge.gd
deny: prototypes/09_strategy/project.godot
deny: prototypes/09_strategy/tests/cutscene_script_s2_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s3_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s4_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s5_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s6_*.gd
```

---

## 1. できるようになること

再生中にプレイヤーがマウスを動かすと、「スクリプト制御」の文がその位置を読める。例：

```lua
-- 物をマウスに付いて来させる
local mx, my = input.mouse()
obj.ox = mx - obj.x
obj.oy = my - obj.y
-- 左ボタンを押している間は半透明
if input.button("left") then obj.alpha = 0.5 end
```

## 2. 用語

- **画面の座標**：演出の画面の中心が (0, 0)。右が +x、下が +y。`obj.x`・`obj.y` と同じ数え方・同じ単位（作品の 1920×1080 の画素。窓の大きさや拡大率が違っても同じ値）。
- **写し（snapshot）**：ある1コマの間のマウスの状態を固めた辞書。同じコマの中では、どの文も同じ値を読む。
- **決まった値**：x=0、y=0、inside=false、どのボタンも押していない、回数 0。マウスが届かない場所（書き出し・小さい絵・戦闘中の演出など）で返す。
- **小段**：1つの PR にする作業の単位。

## 3. Lua から見える形

新しい入れ物 `input` を、文の囲いに足す（`obj` は AviUtl2 の名前なので足さない）。`require` で読む部品と、テキストの `<?…?>` からも読める。どれも誤りにしない。

| 呼び方 | 返す値 |
|---|---|
| `local x, y, inside = input.mouse()` | 画面の座標。inside は「シーンの枠の中にあり、窓の上にある」 |
| `local down, pressed, released = input.button(name)` | 今押している／このコマで押した／このコマで離した |
| `local count, x, y = input.clicks(name)` | 演出の場面が始まってから押した回数と、最後に押した場所（画面の座標） |

- `name` は `"left"`（省いた時も）・`"right"`・`"middle"`。ほかの値は、全部「押していない」・0。
- `pressed`・`released` は、そのコマの間に文が何回動いても同じ値。**数えたい時は `pressed` を足さず `clicks` の回数を使う**（説明の文もこう案内する）。
- 1コマの中で押して離した時は、down=false、pressed=true、released=true。
- マウスが画面の外（余白）にある時は、x・y は枠を超えた値のまま、inside=false。inside は描画面の関数で「`Cuts.scene_rect(shot).has_point(舞台の点)` かつ窓の上」として決める（1920×1080 でないシーンでも同じ）。
- 窓の外へ出た・窓が後ろに回った時は、位置は最後の値、inside=false、ボタンは全部離した扱い。対象は `NOTIFICATION_WM_MOUSE_EXIT`・`NOTIFICATION_WM_WINDOW_FOCUS_OUT`・`NOTIFICATION_APPLICATION_FOCUS_OUT`・演出画面の非表示。
- 押した合図を受けていないボタンの「離した」は、何もしない。
- 入れ子の場面の中の文にも、一番外の画面の座標を返す。
- カメラの帯で画面が動いていても、返すのは画面上の位置（カメラの中の位置には直さない）。
- グループ制御の下の物は、グループのずれの分だけ、上の例の「付いて来る」位置がずれる（`obj.x` はグループのずれを含まない）。

## 4. 作り方（型と部品）

### 4.1 `cutscene_script_input.gd`（新規。画面の部品を持たない）

```gdscript
extends RefCounted

const BUTTONS := ["left", "right", "middle"]

static func neutral() -> Dictionary                 # 決まった値の写し（毎回新しい辞書）
static func use(snapshot: Dictionary) -> void       # 今から動かす文に渡す写し。空の辞書は neutral()
static func current() -> Dictionary                 # 入れていなければ neutral()

class Collector extends RefCounted:
	func move(point: Vector2, inside: bool) -> void # point は画面の座標
	func leave() -> void                            # 窓の外：inside=false、ボタンを全部離す
	func press(button: String, point: Vector2) -> void
	func release(button: String) -> void
	func release_all() -> void
	func reset() -> void                            # 回数とボタンを消す。位置と inside は残す
	func take() -> Dictionary                       # 写しを返し、pressed・released の印を消す
	func peek() -> Dictionary                       # 印を消さずに写しを返す
```

写しの形（Lua に渡すので、鍵は文字。GDScript では `snapshot["x"]` の形で書き、`snapshot.x = …` の形（鍵が StringName になり Lua で落ちる）は使わない）：

```json
{"x": 200.0, "y": -100.0, "inside": true,
 "buttons": {
  "left":   {"down": true,  "pressed": true,  "released": false, "count": 1, "x": 200.0, "y": -100.0},
  "right":  {"down": false, "pressed": false, "released": false, "count": 0, "x": 0.0, "y": 0.0},
  "middle": {"down": false, "pressed": false, "released": false, "count": 0, "x": 0.0, "y": 0.0}}}
```

### 4.2 渡し方

- `cutscene_canvas.gd`：
  - `var input_snapshot := {}`（空＝決まった値）。`_sample_frame` で、`Pixels.use` と同じ形で `Cuts.sample` の前に `ScriptInput.use(input_snapshot)`、後に `ScriptInput.use({})`。これで、写しを入れていない描画面（書き出し・小さい絵・診断・戦闘中の演出・編集の枠の計算）は自動で決まった値になる。
  - `func stage_point(global_point: Vector2) -> Vector2`：画面の点 → 画面の座標。`choice_hit` と同じ変換の後、舞台の中心 (960, 540) を引く。
  - `func stage_inside(global_point: Vector2) -> bool`：その点がシーンの枠の中で、窓の上にあるか（3章の inside）。
- `cutscene_script_control.gd`：`run` が `given["input"] = ScriptInput.current()` を足し、Lua 側は `values` を写した後に `o.input = nil` として（`obj` には出さない）、1回ごとの environment に `input` を置く（共用の `library` には置かない）。同じ environment を使う `require` の部品とテキストの `<?…?>` からも読める。`obj.setanchor` の予約名 `anchor_reserved` に `input` を足す。同じ文を動かすたびに、その回の値になる（前の回の値が残らない）。

### 4.3 ゲームの演出画面（`scenario_event_view.gd`、7a）

- 作者の下見（`preview=true`）でも、常に渡す（遊びと同じ画面）。
- `_process` の初め（履歴・「窓を隠す」で止まる判定の後、時計を進める前）で `take()` し、`_canvas.input_snapshot` に入れる。
- 位置：`_input` の一番初め（表示中・履歴なしの判定の後）で `InputEventMouseMotion` を `move` に渡す。**受けても消費しない**。離した合図もここで拾う。
- 押した合図：`_gui_input`（舞台に届いたクリックだけ）で `press`。`_accept_dialogue_action()` **より前に**呼ぶ。そこから `_continue_shot` → `_apply_clock` が次の `take` より前に描くが、その描き直しは前の写しのまま。場面が変われば `reset` で消える。今の「話を進める」動きは変えない。
- 届けないもの：下の ▼・「演出を飛ばす」・会話の操作の部品を押したクリック、会話の操作が出ている時の右クリックとホイール、選択画面が使ったクリック、「窓を隠す」を解除するクリック（隠している間の押した合図は全部数えない）。
- 場面が変わる時（`_show_current`）に `reset()` し、直後に `_canvas.input_snapshot = peek()` も行う（次の場面の最初のコマが前の回数を読まない）。
- 履歴を開く・窓を隠す時は `release_all()` し、印（pressed・released）も捨てる。戻した時に古い pressed を残さない。
- 窓の外・窓が後ろに回る・非表示（3章の通知）の時は `leave()`。
- クリック待ち・選択画面で止まっている間も、今と同じく毎コマ描き直すので、マウスの値は動く（`obj.time` は進まない）。

### 4.4 編集画面の下見（7b）

- 画面部品：下見の操作列（`cutscene_preview_row.gd`）に切替ボタン `StoryMouseTry`「マウスを試す」。説明の文「入の間は、下見でマウスとクリックをスクリプトに渡します。物の選択や移動はできません。」
- 入の間：新しい部品 `cutscene_preview_mouse.gd`（透明な受け皿。下見の一番手前に全面で置く）が、移動・左右中のボタンを集め、`_canvas.input_snapshot` を更新する。手前で受けるので、下の枠の操作は働かない（枠のファイルは変えない）。**中ドラッグの画面移動も、入の間は効かない**（中ボタンはスクリプトに渡る）。ホイールは今の虫眼鏡の処理（`lens._surface_input`）へ渡し、コマ送り・拡大は今のまま。
- 描き直しは `board._render_time()` を使う。一時停止中は、写しが変わった時だけ、同じ時刻で下見を描き直す。
- `take()` は、受け皿の `_process` で1コマに1回呼び、その値を `_canvas.input_snapshot` に入れてから描き直す。
- 時刻 0 に戻した・別の場面を開いたことは、`cutscene_preview_mouse.gd` の `_process` で `board.time`・`board.shot` を見て知り、回数とボタンを消す（`reset()`）。別の場面を開いた時は、切替を切に戻し、`input_snapshot` を空にする。
- 切の間は `input_snapshot` を空にする（＝決まった値）。
- 「シーン再生」の窓と書き出しは、いつも決まった値。
- 切替の状態は保存しない（開き直すと切）。

### 4.5 保存・記録

作品・場面・中断セーブの形は**何も変えない**。マウスの値は記録しない。中断から再開した後は、その時のマウスを読む（回数は 0 から）。スクリプトの `global` に覚えた値は、今までどおり中断セーブに残らない。物語に残したい選択は、今の「選択画面」の帯を使う。

## 5. 小段

| 小段 | 中身 | 作業ブランチ | 依存 | 触るファイル | 担当 |
|---|---|---|---|---|---|
| 7a | `input` の値・描画面の受け渡し・ゲームの演出画面 | `claude/2673-stage7a-mouse-input` | なし（10点とも A に作者決定 2026-12-23） | `cutscene_script_input.gd`(+uid)、`cutscene_script_control.gd`、`cutscene_canvas.gd`、`scenario_event_view.gd`、`cutscene_script_s7_input_values.gd`、`cutscene_script_s7_input_game.gd` | implementer → test-runner → reviewer |
| 7b | 下見の「マウスを試す」 | `claude/2673-stage7b-preview-mouse` | 7a の PR | `cutscene_preview_mouse.gd`(+uid)、`cutscene_preview_row.gd`、`cutscene_editor.gd`（置くための数行だけ）、`cutscene_script_s7_input_preview.gd` | implementer → test-runner → reviewer |
| 7c | 台本を書かない人向けの効果「マウスに合わせて動く」 | 別の仕様書 | 7a・7b | 別の仕様書で決める | — |

`cutscene_editor.gd` は大きく、他の作業も触りやすいので、7b を渡す前に #228 と開いている PR を確かめる。小段は並べて動かさない。

開いている PR との重なり（2026-12-23 に確かめた。渡す前にもう一度確かめる）：

| ファイル | 重なる PR |
|---|---|
| `cutscene_canvas.gd` | #2464 #2456 #2451 #1477 |
| `scenario_event_view.gd` | #2451 |
| `cutscene_preview_row.gd` | #2493 |
| `cutscene_editor.gd` | #2751 ほか多数 |

## 6. 合格試験

画素の試験は段階6の試験（`cutscene_script_s6_camera.gd`）と同じ動かし方。結果は成功と失敗の数で報告する。

### 7a `cutscene_script_s7_input_values.gd`

1. 写しを入れずに文を動かすと、`input.mouse()` は 0, 0, false、`button` は3つとも false、`clicks` は 0, 0, 0。
2. 写し x=200, y=-100 で1章の「付いて来る」の文を動かすと、物の位置が舞台の (1160, 440)。
3. 画素：40×40 の赤い四角に同じ文を付け、描画面の写しを (200, -100) にして描くと、舞台の (1160, 440) が赤、(960, 540) は赤でない。時刻を変えずに写しを (-300, 200) にして描き直すと、(660, 740) が赤、(1160, 440) は赤でない。
4. 左を押している写しで1章の文の `alpha` が 0.5 になり、離した写しで 1.0 に戻る。
5. 入れ子の場面の中の同じ文も、舞台の (1160, 440) に出る。
6. テキストの `<?mes(input.mouse())?>` 相当の文で、本文が `200.0` になる（x=200 の写し。`mes` は最初の値だけを足す）。
7. `input.button("wheel")`・`input.button(1)` は false（誤りにならない）。
8. 描いた後の `ScriptInput.current()` は決まった値。写しを入れていない2つ目の描画面は (0, 0) に描く。
9. `Collector`：`take` の間に押して離す → down=false・pressed=true・released=true・count=1。次の `take` は pressed=false・count=1。`reset` 後は count=0 で位置は残る。`leave` 後は inside=false・down=false。押した合図のない `release` は何もしない。
10. Lua から `input.mouse()` の inside、`input.button()` の down・pressed・released（3値）、`input.clicks()` の count・x・y（3値）、`"right"`・`"middle"` を読み戻すと、写しの値と一致する。
11. `require` で読んだ部品からも `input` が読める。
12. `obj.setanchor("input", …)` は 0 を返し、`input` は壊れない。

### 7a `cutscene_script_s7_input_game.gd`（演出画面に入力の出来事を流す）

1. クリック待ちで止まっている間にマウスを舞台の (400, 300) へ動かすと、時刻は変わらず、次のコマでその画素が赤くなる。
2. 左クリックで今までどおり待ちが解け、次のコマで `clicks("left")` が 1、押した場所が合う。
3. ▼ ボタンのクリック・選択画面のクリック・会話の操作が出ている時の右クリックでは、回数が増えない。
4. 履歴を開いている間に動かしても、写しは変わらない。
5. `changed` で出る保存用の辞書の鍵が、実装前と同じ（新しい鍵が無い）。
7. 余白（シーンの枠の外）では inside=false で、x・y は枠を超えた値のまま。1920×1080 でないシーンでも、枠の内と外が正しい。
8. 窓の外へ出た通知・フォーカスを失った通知の後は、inside=false・down=false。
9. 押した合図のない離した合図は、何も変えない。「窓を隠す」を解除するクリックは数えない。隠して戻した後に古い pressed が残らない。
10. 場面が切り替わった後の最初のコマで、`clicks` の回数は 0。
6. 回帰：`check_cutscene_choice_play.gd`・`check_cutscene_choice_resume_after_decide.gd`、段階1〜6の試験（`cutscene_script_s2_*`〜`cutscene_script_s6_*`）が全部通る。

### 7b `cutscene_script_s7_input_preview.gd`

1. 切の間は、下見の上でマウスを動かしても物は中央のまま。
2. 入の間、一時停止中に動かすと、拡大・表示の移動をした下見でも、指した点の画素が赤くなる。
3. 入の間にドラッグしても、物の x・y の設定値と取り消し履歴は変わらない。
4. 入の間に書き出し用の描画（`cutscene_frame_render.gd` の `render`）をすると、物は中央。
5. 切に戻すと中央に戻り、枠の選択・移動がまた働く。

## 7. 危ない所（独立レビューで見る）

- 止まったまま値だけ変わる時に、文字の下書きや画素の読み戻しの記憶で古い絵が残らないか（6章 7a-3 と 7b-2 で画素を見る）。
- 静的な写しを戻し忘れると、他の描画面に漏れる（7a-8）。
- 左クリックは「話を進める」と同じなので、**クリック待ちの最中に「押して色を変える」遊びは作れない**（押すと先へ進む）。必要になったら、後の小段で「この帯の間はクリックを台本が使う」指定を足す。

## 8. やらないこと（後の段）

キーボード・コントローラー（次の段で、決定・上下左右などの役割の名前で読む）、ホイール、戦闘中の演出でのマウス、カメラの中の位置への変換、入力の記録と再生、マウスの形の差し替え。

## 9. 作者が決めたこと（10点。すべて A に作者決定 2026-12-23）

| # | 質問 | A（おすすめ） | ほかの案 | A を勧める理由 |
|---|---|---|---|---|
| 1 | 位置はどこを基準にする？ | 画面の中心が (0,0)。`obj.x` と同じ数え方 | B：左上が (0,0)／C：物の中心からの差 | 物の位置とそのまま足し引きできる |
| 2 | スクリプトでの呼び名は？ | `input.mouse()` など、こちら専用の名前 | B：`obj.mouse()`／C：`rikky_module.mouse()` | AviUtl2 が後で同じ名前を作ってもぶつからない。C は返す座標の意味が違うので紛らわしい |
| 3 | クリックは何を読める？ | 押している・押した・離した＋押した回数と場所（左・右・中） | B：押しているかだけ／C：操作の一覧を全部 | B は数え間違いやすい。C は初心者に難しい |
| 4 | 画面の外に出たら？ | 値はそのまま返し、「中にいない」印を付ける。窓の外ではボタンを離した扱い | B：画面の端に丸める／C：値なし | 値なしだと台本が止まる。丸めると外に出たことが分からない |
| 5 | クリックはゲームの操作とどう分ける？ | 台本は見るだけ。今までどおり話も進む。ボタンや選択画面を押した分は届けない | B：台本が「使った」と言えば話を進めない／C：待ちの間は届けない | 今の遊び心地が変わらない。B は必要になったら足せる |
| 6 | クリック待ちで止まっている時は？ | マウスは動く（時間は止まったまま） | B：全部止める | 「止めた画面をマウスで眺める」ができる |
| 7 | 動きを記録して再現する？ | しない。試験と書き出しは決まった値 | B：最後の場所だけ中断セーブに残す／C：全部記録 | 保存の形を変えずに済む。このゲームは厳密な再現を目標にしていない |
| 8 | 編集画面の下見では？ | 「マウスを試す」ボタンを押した時だけ渡す | B：再生中は自動で渡す／C：いつも渡す | 物を動かす編集とぶつからない |
| 9 | どこで効くようにする？ | 物語の演出と下見。戦闘中の演出は後で | B：戦闘中も位置だけ／C：戦闘中もクリックまで | 戦闘のクリックは部隊の操作と取り合う |
| 10 | スクリプトを書かない人向けは？ | 次の小段で効果「マウスに合わせて動く」を足す | B：同時に作る／C：スクリプトだけ | 土台を先に確かめてから、画面の部品を足す |
