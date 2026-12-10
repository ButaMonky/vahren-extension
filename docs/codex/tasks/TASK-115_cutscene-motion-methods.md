# TASK-115：演出の「移動方法」（AviUtl 式）と「クリック待ちの間も動き続ける」、言葉の表
- 元 Issue：#630（演出の土台・第2段階）。前提：TASK-114（PR #635、クリック待ちの区切りと `cutscene_clock.gd`）が取り込まれてから着手する。
- 元：`prototypes-02-09`（TASK-114 の取り込み後）。単独の作業。決まりは今まで通り（#228 の流れ）。
- 設計：プロジェクト資料 `claude/cutscene-foundation-draft.md`・`claude/cutscene-aviutl-ae-features.md`。

- ファイルの場所：`scripts/`・`shaders/`・`data/`・`tests/` は `prototypes/09_strategy/` の中。`docs/` はリポジトリの直下。
## 作者と決めたこと（2026-12-04）
- 画面の言葉は AviUtl に合わせる。設定で「AviUtl の呼び名／After Effects の呼び名」を切り替えられる。
- 動き方は AviUtl の「移動方法」の考え方で選ぶ。「開始値→終了値の型（イージング）」と「開始値＋変化量の型（移動量指定。1秒あたり／1フレームあたり）」の両方を用意する。
- クリック待ちで止まっている間も動かしたい物は、物（帯）ごとのチェック「クリック待ちの間も動き続ける」で決める。中の計算は TASK-114 の t（本線の時刻）と e（経過時間）。
- AviUtl の基本の機能は全部作り直す方針。この作業はそのうち「移動方法」の部分。

## 1. データ
今のキーの形はそのまま：`track.keys[項目] = [[秒, 値, 移動方法, 設定], ...]`。3番目（移動方法）は「そのキーから次のキーまで」の動き方。4番目（設定）は今は `curve` の取っ手 `[x1,y1,x2,y2]` だけだが、新しい移動方法では辞書を置く。

```json
{"id": "fire", "kind": "portrait", "start": 0.0, "end": 12.0,
 "run_during_wait": true,
 "keys": {
   "x":        [[0.0, 400, "linear"], [2.0, 900, "inout"], [4.0, 900, "linear"]],
   "y":        [[0.0, 700, "spline"], [1.0, 600, "spline"], [2.0, 700, "spline"], [3.0, 650, "linear"]],
   "rotation": [[0.0, 0, "rate", {"rate": 90.0, "unit": "second"}]],
   "scale":    [[0.0, 6.0, "repeat", {"period": 1.2}], [6.0, 6.6, "linear"]],
   "opacity":  [[0.0, 0.8, "random", {"interval": 0.08, "seed": 7}], [12.0, 1.0, "linear"]]
 }}
```

### 1-1. 移動方法の一覧（id は保存用。画面の名前は 3 章の言葉の表から引く）
| id | AviUtl の呼び名 | 動き |
|---|---|---|
| `linear` | 直線移動 | 今と同じ（一定の速さ） |
| `in` / `out` / `inout` | 加減速移動（加速／減速／加速＋減速） | 今と同じ |
| `curve` | （ベジェのイージング） | 今と同じ。取っ手 `[x1,y1,x2,y2]` |
| `step` | 瞬間移動 | 今と同じ（次のキーの時刻で値が切り替わる） |
| `spline` **新** | 曲線移動 | 前後のキーの値を通るなめらかな線（Catmull-Rom。端は同じ点を繰り返す）。色の項目では `linear` と同じ |
| `ignore_mid` **新** | 中間点無視 | このキーから、`ignore_mid` でない次のキー（無ければ最後のキー）まで、途中のキーを無視して直線で動く |
| `rate` **新** | 移動量指定 | 値＝このキーの値＋`rate`×（経過）。`unit` は `"second"`（1秒あたり）か `"frame"`（1フレームあたり、60 フレーム＝1秒）。次のキーの値は使わず、次のキーの時刻でその値に切り替わる。**最後のキーなら帯の終わりまでずっと続く** |
| `random` **新** | ランダム移動 | このキーの値と次のキーの値のあいだの乱数を `interval` 秒ごとに選ぶ（間は直線でつなぐ）。乱数は `seed`・帯の id・区間の番号から作る自前の計算（同じデータなら同じ絵）。最後のキーなら、このキーの値を中心に ±`range`（設定、既定 0）で続く |
| `repeat` **新** | 反復移動 | このキーの値と次のキーの値を `period` 秒で往復する（なめらかな往復＝cos）。最後のキーなら、このキーの値を中心に ±`range` で往復が続く |

- 設定の範囲：`rate` は -100000〜100000、`interval` は 0.01〜10、`period` は 0.02〜60、`range` は 0〜100000、`seed` は 0〜2147483647 の整数。検査（`cutscene_sample.gd` の `_keys_match` まわり）で、範囲外・型違いはエラーにする（文は日本語、AviUtl の呼び名で）。
- 今の `_keys_match` はキーの3番目を `EASINGS` で、4番目を curve の取っ手として確かめているので、新しい移動方法の id と辞書の設定を通すように直す（`cutscene_motion.gd` の `METHODS`・`valid_settings` を使う）。`EASINGS` 自体は他でも参照しているので消さない。
- 文字・表情など切り替えだけの項目（`is_discrete_channel` が真）は今まで通り `step` だけ。
- 既存の `keyframes.gd` は戦闘・マップギミックでも使うので**変えない**。新しい計算は演出専用の新しい部品に置く（2 章）。

### 1-2. 「クリック待ちの間も動き続ける」
- 帯に `run_during_wait: bool`（無ければ false）。
- false：今まで通り、本線の時刻 t でキーを読む（クリック待ちの間は止まる）。
- true：その帯の中の時刻を「帯の始まり＋（e −帯の始まりの時点の e）」で読む。e は TASK-114 の経過時間。帯の始まりの時点の e は `cutscene_clock.gd` の `elapsed_at(stops, waits, track.start)`。
  - 例：stop が 3.0 秒にあり 5 秒待った。帯（start 0）は待っている間も 3.0→8.0 秒ぶん進む。待ちが解けた後も 5 秒先の位置のまま続く。
  - 帯の表示期間（start〜end）は t で決める（t が end を過ぎたら消える）。キーを読む時刻だけが e 基準。
  - 最後のキーを過ぎた後は、最後のキーの移動方法が `rate`・`random`・`repeat` なら続き、それ以外は最後の値で止まる。

## 2. 新しい部品 `scripts/strategy/cutscene_motion.gd`（計算だけ、画面なし）
```gdscript
extends RefCounted
const METHODS := ["linear", "in", "out", "inout", "curve", "step", "spline", "ignore_mid", "rate", "random", "repeat"]
const ENDLESS := ["rate", "random", "repeat"]   # 最後のキーでも続くもの
const FRAMES_PER_SECOND := 60.0

static func sample(keys: Array, time: float, track_id: String) -> Variant   # 数は float、色は Color
static func valid_settings(method: String, settings: Variant) -> String     # 問題が無ければ ""
static func key_time(track: Dictionary, t: float, clock: Dictionary) -> float
	# clock = {"e": float, "stops": PackedFloat64Array, "waits": PackedFloat64Array}。空の辞書なら t をそのまま返す
```
- `sample` は `linear`〜`step` の区間では `keyframes.gd` と全く同じ値を返すこと（既存の演出が 1 画素も変わらない）。
- `cutscene_sample.gd` の `_track_pose` で、`Keyframes.sample` の代わりに `cutscene_motion.gd` の `sample` を使う。
- `Cuts.sample(shot, time, include_trails, origins, clock := {})` に引数 `clock` を足し、帯ごとに `key_time` で読む時刻を決める。入れ子のシーン（composition）の中も同じ clock を渡す（中のシーンの run_during_wait も効く）。
- `cutscene_canvas.gd` の `seek(time, playing, clock := {})` に引数を足して `Cuts.sample` へ渡すだけ（描き方は変えない）。
- `scenario_event_view.gd` と `cutscene_editor.gd` は TASK-114 の State から `{"e": state.e, "stops": ..., "waits": state.waits}` を作って `seek` に渡す。

## 3. 言葉の表（AviUtl／After Effects の呼び名）
- 新しいデータ `data/system/terms.json`：
```json
{"comment": "演出エディターの画面の言葉。styles の順で選べる。足りない言葉は aviutl の呼び名を使う。",
 "styles": {"aviutl": "AviUtl の呼び名", "ae": "After Effects の呼び名"},
 "terms": {
   "motion.linear":     {"aviutl": "直線移動",   "ae": "リニア"},
   "motion.in":         {"aviutl": "加速移動",   "ae": "イーズイン"},
   "motion.out":        {"aviutl": "減速移動",   "ae": "イーズアウト"},
   "motion.inout":      {"aviutl": "加減速移動", "ae": "イージーイーズ"},
   "motion.curve":      {"aviutl": "ベジェ移動", "ae": "ベジェ（速度グラフ）"},
   "motion.step":       {"aviutl": "瞬間移動",   "ae": "停止（ホールド）"},
   "motion.spline":     {"aviutl": "曲線移動",   "ae": "自動ベジェ"},
   "motion.ignore_mid": {"aviutl": "中間点無視", "ae": "時間ロービング"},
   "motion.rate":       {"aviutl": "移動量指定", "ae": "エクスプレッション：time×速さ"},
   "motion.random":     {"aviutl": "ランダム移動", "ae": "エクスプレッション：wiggle"},
   "motion.repeat":     {"aviutl": "反復移動",   "ae": "エクスプレッション：ループ（往復）"},
   "track.run_during_wait": {"aviutl": "クリック待ちの間も動き続ける", "ae": "クリック待ちの間も動き続ける"},
   "marker.stop":       {"aviutl": "クリック待ち", "ae": "クリック待ち（停止マーカー）"},
   "marker.label":      {"aviutl": "ラベル",     "ae": "コンポジションマーカー"},
   "unit.second":       {"aviutl": "1秒あたり",  "ae": "1秒あたり"},
   "unit.frame":        {"aviutl": "1フレームあたり", "ae": "1フレームあたり"},
   "object":            {"aviutl": "オブジェクト", "ae": "レイヤー"},
   "group_control":     {"aviutl": "グループ制御", "ae": "親とリンク（ヌル）"},
   "scene":             {"aviutl": "シーン",     "ae": "プリコンポジション"},
   "midpoint":          {"aviutl": "中間点",     "ae": "キーフレーム"}
 }}
```
- 新しい部品 `scripts/editor/editor_terms.gd`：
```gdscript
extends RefCounted
static func text(id: String) -> String       # 今の呼び名の文字。無い id は id をそのまま返す（試験で見つける）
static func style() -> String                 # "aviutl" か "ae"
static func set_style(value: String) -> void  # 保存は editor_settings.gd と同じ user://editor_settings.json の "term_style"
signal style_changed   # （static なので、通知は editor_settings.gd の signal term_style_changed で行う）
```
- エディターの設定の窓（`editor_settings.gd`）に「画面の言葉」OptionButton（AviUtl の呼び名／After Effects の呼び名）。既定は AviUtl。切り替えると演出エディターの該当する文字（移動方法の一覧・帯のチェック・目印の種類）がその場で変わる。
- TASK-114 で定数にまとめた文字（「クリック待ち」「ラベル」など）を、この表から引くように置き換える。
- tooltip には、もう一方の呼び名も添える（例：「移動量指定（After Effects では time×速さ のエクスプレッション）」）。初心者が両方の言葉を覚えられるように。

## 4. 画面（`cutscene_editor.gd`）
- キーの区間の設定欄（今 `Ease`＝`motion_ease_editor.gd` を出している所）の上に「移動方法」OptionButton を足す。項目は 1-1 の順、名前は言葉の表から。
  - `in`/`out`/`inout`/`curve` を選んだら、今の `motion_ease_editor.gd`（曲線のグラフ）をその下に出す。
  - `rate`：「変化量」SpinBox ＋「1秒あたり／1フレームあたり」OptionButton。
  - `random`：「間隔（秒）」「種」、最後のキーなら「幅」。
  - `repeat`：「周期（秒）」、最後のキーなら「幅」。
  - 最後のキーでも選べるのは `ENDLESS` の3つ（それ以外は灰色にして tooltip「最後の中間点では、続いて動く移動方法だけ選べます。」）。
  - 変更はすべて元に戻す（Undo）に入る。
- キーの一覧の「つなぎ方」の列（今 `等速`/`加速`… の文字）を言葉の表の名前に変える。
- 帯の設定の上の方に、チェック「クリック待ちの間も動き続ける」（言葉の表 `track.run_during_wait`）。tooltip「炎のゆらめきや回る飾りなど、クリック待ちで止まっている間も動かしたい物に付けます。」
- 時間軸の帯の上に、run_during_wait の帯は小さな「∞」印を出す。
- `motion_ease_editor.gd` は他の画面でも使うので変えない（演出エディターで包んで使う）。

## さわってよいファイル
- 新規：`scripts/strategy/cutscene_motion.gd`、`scripts/editor/editor_terms.gd`、`data/system/terms.json`（`.uid` も）
- `scripts/strategy/cutscene_sample.gd`（`_track_pose`・`sample` の引数・キーの検査）
- `scripts/strategy/cutscene_canvas.gd`（`seek` の引数を渡すだけ）
- `scripts/strategy/cutscene_editor.gd`（移動方法の欄・帯のチェック・言葉の表への置き換え）
- `scripts/strategy/scenario_event_view.gd`（clock を渡すだけ）
- `scripts/editor/editor_settings.gd`（「画面の言葉」の欄と保存）
- 試験（新規）：`tests/check_cutscene_motion.gd`、`tests/check_cutscene_run_during_wait.gd`、`tests/editor_cutscene_motion_methods.gd`、`tests/check_editor_terms.gd`
- `docs/editor-guide.md`（移動方法の表と「クリック待ちの間も動き続ける」の説明）
- 報告書 `docs/codex/reports/YYYY-MM-DD_issue-630-motion-methods.md`

さわらない：`scripts/keyframes.gd`、`scripts/editor/motion_ease_editor.gd`、帯の種類と描く順（#623 は別）。

## 合格の試験
1. `check_cutscene_motion.gd`（計算）
   - `linear`/`in`/`out`/`inout`/`curve`/`step` は、0〜区間の端まで 0.01 秒刻みで `keyframes.gd` と同じ値（誤差 1e-9）。色の項目も同じ。
   - `spline`：各キーの時刻でちょうどそのキーの値を通る。3点以上で途中がなめらか（隣の刻みの差が急に跳ねない）。
   - `ignore_mid`：途中のキーの値に関係なく、始まりと終わりを直線で結ぶ。
   - `rate`：1秒あたり 90 なら t=2.5 で 225。1フレームあたり 1.5 なら t=1.0 で 90。最後のキーなら帯の終わりまで増え続ける。次のキーの時刻でその値に切り替わる。
   - `random`：値が必ず2つの値のあいだ。同じデータなら何回呼んでも同じ値。`seed` を変えると変わる。`interval` ごとの点の間は直線。
   - `repeat`：`period` ごとに同じ値に戻る。半周期でもう一方の値。
   - 検査：設定の範囲外・型違い・最後のキーに `ENDLESS` 以外の新しい方法が無いこと（既存の `linear` 等は最後のキーにあってもよい＝今まで通り）。
2. `check_cutscene_run_during_wait.gd`
   - stop（3.0 秒）で 5 秒待つ。run_during_wait の帯（`rotation` が `rate` 90/秒）は、待っている間に角度が 450 度増える。チェックの無い帯は止まったまま。
   - 待ちが解けた後、チェックありの帯は 5 秒先の位置で続く。
   - TASK-114 の State の to_dict → from_dict で再開しても同じ角度。
   - 入れ子のシーンの中の run_during_wait の帯も同じに動く。
   - clock を渡さない（空の辞書）ときは今まで通り t で読む。
3. `editor_cutscene_motion_methods.gd`
   - 移動方法を順に選び、設定欄が切り替わる。保存・読み込みで同じ。Undo で戻る。
   - 最後のキーで `ENDLESS` 以外が選べない。
   - 帯のチェックを入れて保存・読み込み・Undo。∞ 印が出る。
   - xvfb で設定欄と時間軸の画像を書き出し、報告書に貼る（AviUtl の呼び名と AE の呼び名の両方）。
4. `check_editor_terms.gd`
   - `terms.json` のすべての言葉に aviutl と ae がある。`text()` が呼び名の切り替えで変わる。無い id は id のまま。
   - 演出エディターの中の画面の文字で、言葉の表にある語（移動方法・帯のチェック・目印の種類）が直書きされていないこと（ソースの文字列を調べる）。
5. 今ある演出・イベントの試験がすべて通ること（本数を報告書に）。今ある演出の見本を `sample` で 0.1 秒刻みに読み、TASK-115 の前と後で値が同じこと。

## 確認できないこと（報告書に書く）
- AviUtl 本体の「曲線移動」「ランダム移動」「反復移動」と、形の細かい所が同じかどうか（AviUtl の中身は使わず、同じ考え方で作り直しているため）。作者が触って違和感があれば直す。
