# TASK-114：演出の「クリック待ち」の区切りと2本の時刻（演出の土台・第1段階）
- 元 Issue：#630（演出の土台）。関連：#626（会話を演出の中で進める）、#627（画面は AviUtl・AE 方式）。
- 元：`prototypes-02-09`（526b549 以降）。単独の作業。決まりは今まで通り（AGENTS.md・#228 の流れ：着手記録 → 1 Issue 1 枝 1 PR 1 報告書）。
- 設計のたたき台：プロジェクト資料 `claude/cutscene-foundation-draft.md`（作者と決めたこと）。

## 作者と決めたこと（2026-12-04）
- 演出の中身は Flash 式：時間で流れる動画と、クリックまで止まって待つゲームの両方として動く。
- 画面の言葉は AviUtl に合わせる（後で AviUtl／After Effects の呼び名を切り替える。この作業では切り替えは作らないが、新しく足す文字は 1 か所の定数にまとめる）。
- 「2つの時計」は画面に出さない。中の計算は「本線の時刻 t（クリック待ちで止まる）」と「経過時間 e（止まらない）」の 2 本で持つ。e を使って動き続ける物（チェック「クリック待ちの間も動き続ける」）と、AviUtl の移動方法（移動量指定など）は **第2段階（別の作業）**。この作業では e を計算して渡せるところまで。
- 区切りを置かなければ、今までと全く同じに時間だけで流れる（古い演出はそのまま動く）。

## 1. データ（`shot.markers` の各項目に足す）
```json
{"markers": [
  {"time": 2.0, "name": "あいさつ", "kind": "label"},
  {"time": 3.5, "name": "待ち1", "kind": "stop", "preview_wait": 2.0}
]}
```
- `kind`：`"label"`（今までの目印。飛び先の名前。止まらない）か `"stop"`（クリック待ち）。**無ければ `"label"`**。
- `preview_wait`：エディターの下見で、クリック待ちを何秒待ってから自動で進めるか。`stop` のときだけ意味がある。0〜60、無ければ 1.0。遊ぶ側では使わない。
- 検査（`cutscene_sample.gd` の `_marker_problem`）：`kind` が上の 2 つ以外ならエラー「目印「%s」の種類は ラベル か クリック待ち を指定してください。」。`preview_wait` が数でない・範囲外ならエラー。同じ時刻に `stop` が 2 つ以上ならエラー（同じ時刻の label と stop は可）。
- 演出の長さちょうど（`time == duration`）の stop は可（最後で止まってクリックで終わる）。

## 2. 新しい部品 `scripts/strategy/cutscene_clock.gd`（画面に頼らない計算だけ）
`extends RefCounted`。Godot のノードを使わない。同じ入力なら同じ結果。

```gdscript
const KIND_LABEL := "label"
const KIND_STOP := "stop"

static func stop_times(shot: Dictionary) -> PackedFloat64Array      # stop の時刻を小さい順に
static func label_time(shot: Dictionary, name: String) -> float     # 無ければ -1.0（後の goto 用）

class State:
	var t := 0.0              # 本線の時刻（クリック待ちで止まる）
	var e := 0.0              # 経過時間（止まらない）
	var next_stop := 0        # まだ通っていない最初の stop の番号
	var waiting := false      # いま stop で止まっているか
	var waits := PackedFloat64Array()  # 通った（または止まっている）stop ごとの待った秒数
	var finished := false     # t が duration に着き、そこに止まる stop も無い／解かれた
	func to_dict() -> Dictionary      # セーブ用（t, e, next_stop, waiting, waits, finished）
	static func from_dict(d: Dictionary) -> State

static func advance(state: State, stops: PackedFloat64Array, duration: float, delta: float) -> void
static func release(state: State) -> void          # クリック。waiting を解く（waiting でなければ何もしない）
static func elapsed_at(stops: PackedFloat64Array, waits: PackedFloat64Array, t: float) -> float
```
- `advance`：`e += delta`。waiting 中は `waits[next_stop] += delta` だけ。そうでなければ t を進め、次の stop の時刻を越えるなら **t をその時刻で止めて** `waiting = true`、余った時間はその stop の待ち時間に足す（1 回の delta で stop を飛び越さない）。t が duration に着いたら、そこに stop が無ければ `finished = true`。
- `release`：`waiting = false`、`next_stop += 1`。duration ちょうどの stop を解いたら `finished = true`。
- `elapsed_at`：t までに通った stop の待ち時間を足した e（巻き戻し・途中再開で e を作り直す用）。`elapsed_at(stops, state.waits, state.t) == state.e` が常に成り立つこと（浮動小数の誤差 1e-6 まで）。
- 1 回の `advance` で複数の stop に着くことはない（最初の stop で止まる）。

## 3. 遊ぶ側（`scripts/strategy/scenario_event_view.gd`）
- `_clock` を `cutscene_clock.gd` の State に置き換える。`_process` で `advance`、`_canvas.seek(state.t, not state.waiting and not state.finished)`。
- waiting 中は、画面の右下（会話の窓の邪魔にならない位置）に「▼」の印を点滅させる（文字は定数 `TEXT_CLICK_WAIT := "クリックで次へ"` を tooltip に）。
- 次のどれかで `release`：画面の左クリック、Enter、Space、`ui_accept`。waiting でないときのクリックは何もしない（誤クリックで飛ばない）。
- 今の「次へ」ボタン（演出を丸ごと飛ばす）は残す。名前を「演出を飛ばす」に変える。
- `finished` になったら今まで通り `_advance()`。
- `changed` で渡す状態に、演出の途中なら `{"shot_clock": state.to_dict()}` を足す。`begin(..., previous)` で渡されたら、そこから再開できること（t・e・waiting が同じ、絵も同じ）。
- stop の無い演出は今までと同じ動き（時間で流れて終わる）。

## 4. エディター（`scripts/strategy/cutscene_editor.gd`）
- 目印の設定（今の `_marker_list`・`_marker_name`・秒・フレーム）の行に、
  - 「種類」OptionButton：`ラベル`／`クリック待ち`
  - 「下見で待つ秒数」SpinBox（0〜60、0.1 刻み）。種類がクリック待ちのときだけ有効。tooltip「エディターの下見では、クリックの代わりにこの秒数だけ止まってから進みます。遊ぶ画面ではクリックするまで止まります。」
  - 変更は元に戻す（Undo）に入ること。
- 時間軸の目印の表示：ラベルは今の形、クリック待ちは形と色を変える（例：下向きの三角＋縦の点線を全段に通す）。マウスを乗せると「クリック待ち：名前（下見では n 秒）」。
- 再生（`_process`）：State を使う。クリック待ちに着いたら止まり、ボタンは「▶ 続ける（クリック待ち）」に変わる。`preview_wait` 秒たつか、▶ を押すと進む。止まっている間も時刻の表示は変わらない。
- 再生位置を手で動かした（シーク）ときは、State をその t から作り直す（その t より前の stop は通過済み・待ち時間は `preview_wait` で埋める）。
- 「クリック待ちを飛ばして再生」のチェック（既定 off）：on なら今まで通り止まらずに流す。

## 5. 新しい文字はまとめる
- この作業で足す画面の文字（「クリック待ち」「ラベル」「下見で待つ秒数」「演出を飛ばす」「クリックで次へ」など）は、各ファイルの先頭の定数にまとめる。後の作業で「言葉の表（AviUtl／AE の切り替え）」に移す。

## さわってよいファイル
- `prototypes/09_strategy/scripts/strategy/cutscene_clock.gd`（新規、`.uid` も）
- `prototypes/09_strategy/scripts/strategy/cutscene_sample.gd`（`_marker_problem` と目印の定数だけ）
- `prototypes/09_strategy/scripts/strategy/cutscene_editor.gd`（目印の設定欄・時間軸の目印の表示・再生）
- `prototypes/09_strategy/scripts/strategy/scenario_event_view.gd`
- `prototypes/09_strategy/tests/check_cutscene_clock.gd`、`tests/check_event_view_click_wait.gd`、`tests/editor_cutscene_stop_markers.gd`（新規、`.uid` も）
- `docs/editor-guide.md`（演出の節に「クリック待ち」の説明を数行）
- 報告書 `docs/codex/reports/YYYY-MM-DD_issue-630-stop-markers.md`

さわらない：`cutscene_canvas.gd`（描き方は変えない）、`scenario_event.gd`（流れの仕組み）、帯の種類・描く順（#623 は別の作業）。

## 合格の試験
1. `check_cutscene_clock.gd`（計算だけ）
   - stop の無い演出：delta を足していくと t == e、duration で finished。
   - stop 1 つ（3.5 秒）：0.4 秒刻みで進めると t は 3.5 で止まり waiting、e は進み続ける。release で再び進む。
   - 1 回の delta（例 10 秒）で stop を飛び越さない。余りは待ち時間に入る。
   - duration ちょうどの stop：finished にならず waiting、release で finished。
   - どの時点でも `elapsed_at(stops, waits, t) == e`。to_dict → from_dict で同じ状態。
   - `label_time`、`stop_times` の並び（データの順がばらばらでも小さい順）。
   - 検査：kind 不正・preview_wait 不正・同じ時刻の stop 2 つでエラー、kind 無しの古い目印は通る。
2. `check_event_view_click_wait.gd`（遊ぶ側、画面なし）
   - stop のある演出を `_process` で進め、stop で止まり、何秒待っても次の場面へ進まない。`ui_accept` を送ると進み、最後に次の場面へ。
   - waiting でないときのクリックで飛ばない。「演出を飛ばす」で丸ごと飛ぶ。
   - 途中の `changed` の状態から `begin(..., previous)` で再開し、t・e・waiting が同じ。
   - stop の無い演出は今まで通り時間で終わる。
3. `editor_cutscene_stop_markers.gd`（エディター）
   - 目印の種類・待つ秒数を変えて保存・読み込み、Undo で戻る。
   - 再生でクリック待ちに止まり、preview_wait 後に進む。「クリック待ちを飛ばして再生」で止まらない。
   - xvfb で時間軸の画像を書き出し、ラベルとクリック待ちの見た目が違うことを報告書に貼る。
4. 今ある演出の試験（`tests/` の cutscene・event_view 関係）がすべて今まで通り通ること。報告書に本数を書く。

## 確認できないこと（報告書に書く）
- 実際の PC（Windows）での操作感（クリック・Enter の反応）。
