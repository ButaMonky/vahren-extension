# #2673 段階7e：演出のスクリプトから効果音を鳴らす

親 Issue：#2673。段階7（`ISSUE-2673-stage7-mouse-input.md`）の順番4。7a・7b（マウス）・7c（効果「マウスに合わせて動く」）・7d（キーとコントローラー）の次。
rikky_module の `soundregister`（スクリプトから音を登録して鳴らす）と同じ役目を、こちら独自の形で作る。rikky_module の説明書・コードは再配布できないので、写さない・移植しない。AviUtl2 の関数ではない。

**状態：9章の6点は、6点とも A に作者決定 2026-12-23。#2794・#2795 は取り込み済み。独立点検の指摘は本文に反映した。**

担当・作業ブランチ・PR・競合確認は、渡す前に #228 に記録する。

```scope
allow: docs/codex/tasks/ISSUE-2673-stage7e-script-sound.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_sound.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_sound.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_control.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: .gitignore
allow: prototypes/09_strategy/tests/cutscene_script_s7_sound_*.gd
allow: prototypes/09_strategy/tests/cutscene_script_s7_sound_*.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/project.godot
deny: prototypes/09_strategy/scripts/audio/audio.gd
deny: prototypes/09_strategy/scripts/bridge.gd
deny: prototypes/09_strategy/scripts/gimmick_view.gd
deny: prototypes/09_strategy/tests/cutscene_script_s2_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s3_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s4_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s5_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s6_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s7_input_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s7_follow_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s7_key_*.gd
```

---

## 1. できるようになること

「スクリプト制御」の文から、効果音を鳴らせる。

```lua
-- この物が出て1秒たったら、雷を1回鳴らす
if obj.time >= 1 then sound.play("thunder") end
```

```lua
-- Z キーを押した時に鳴らす（押しっぱなしでも1回）
if input.key("z") then sound.play("rumble") end
```

```lua
-- 大きさ（100が元のまま）・左右（-100が左、100が右）・速さ（100が元のまま）
if input.key("x") then sound.play("water_rush", {volume=60, pan=-80, speed=150}) end
```

## 2. 用語

- **音の帯**：時間軸に置いた音の帯（今ある機能。時間が来ると鳴る）。
- **呼び始め**：前のコマでは呼ばれていなくて、このコマで呼ばれたこと。
- **描画面**：演出の絵を描く部品（`cutscene_canvas.gd`）。ゲーム・下見・書き出し・小さい絵がそれぞれ持つ。

## 3. Lua から見える形

新しい入れ物 `sound` を、`input` と同じ所（1回ごとの environment）に置く。`require` の部品とテキストの `<?…?>` からも読める。`obj.setanchor` の予約名 `anchor_reserved` に `sound` を足す。どちらの呼び方も値を返さない。誤った引数は誤りにせず、無視するか既定にする。

| 呼び方 | すること |
|---|---|
| `sound.play(name)` | 効果音を1回鳴らす |
| `sound.play(name, {volume=100, pan=0, speed=100})` | 大きさ 0〜200、左右 -100〜100、速さ 25〜400（範囲の外は丸める。速さは音の高さも変わる） |
| `sound.stop()` | **台本が鳴らした音**を全部止める（音の帯と台詞の声は止めない） |
| `sound.stop(name)` | その名前で台本が鳴らした音を止める |

1回の文で受け付けるのは 16 件まで（`play` と `stop` を合わせて）。文が誤り・命令数の上限で止まった回は、何も鳴らさない（今の「何も変えない」と同じ）。

### 3.1 `name` の探し方（この順）

1. **音の帯の名前**：その文がある場面の音の帯のうち、設定欄の「トラック名」（帯の `name`、無ければ `title`、無ければ `id` の順）が同じ最初の帯（無ければ一番外の場面の帯）。帯が「無効」でもよい（時間では鳴らず、台本からだけ鳴る音の置き場になる）。使うのは素材のファイルだけで、帯の音量・左右・開始位置などは使わない。オーディオバッファの帯は対象外。
2. **作品のフォルダの `sounds/` の中のファイル**：`"決定.wav"`・`"ui/決定.ogg"`。拡張子は wav・ogg・mp3。無ければ同梱の `res://data/strategy/sounds/`。`sounds/` の外へ出る書き方（`..`、絶対の場所）は断る。場所の確かめは `Assets.resolve` を通し、結果が `sounds/` の下であることも確かめる。ファイルは 64 MiB まで。
3. **同梱の効果音の名前**：`thunder`・`rumble`・`rain_loop`・`water_rush`（`res://assets/sounds/<名前>.wav`）。

帯の素材の場所は、今の帯と同じく `Rig.image_path(Canvas.SOURCE_BASE, …)` を通す。

見つからない・ファイルの長さが 30 秒を超える・読めない時は鳴らさず、同じ名前につき1回だけログに出す。長さは全部を読み込む前に `probe_audio_length` で調べて覚える。「30秒」は実際に鳴る時間でもあり、速さを下げて 30 秒より長くなる分は 30 秒で止める。音は繰り返さない（ファイルに繰り返しの指定があっても、写しを作って切る）。

## 4. 鳴る決まり

### 4.1 毎コマ呼ばれても鳴り直さない

- 鳴るのは**呼び始め**の時だけ。呼び続けている間は鳴り直さない（音が終わった後も）。呼ばないコマがあって、また呼ぶと鳴る。
- 「同じ呼び出し」は、**物（帯）＋名前**（入れ子の場面では場面の道順も）で見分ける。鍵は「道順｜物の帯の `split_group`（無ければ `id`）｜名前」で、台本の順番は含めない。分割の境目で鳴り直さず、1つの物に付けた2つの台本が同じ名前を呼んでも1回。テキストの `<?…?>` にも物の `id` を渡す。大きさ・左右・速さを変えても、呼び続けている間は鳴り直さない。
- 1コマの中で何度呼んでも1回（`obj.multiobject` を含む）。
- 残像・モーションブラーの過去の時刻の採時（`cutscene_sample.gd` の `Moves.apply` 2か所、描画面の入れ子の残像）では音を集めない。
- 同じ名前の音は同時に **5 つ**まで（戦闘の効果音と同じ数）、台本の音は全部で **32** まで。超える分は鳴らさない（鳴っている音は切らない）。上限や missing・long で鳴らなかった呼び出しも「呼んだ」と覚える（次のコマで何度も試さない）。`sound.stop` は覚えを消さない（呼び続けている台本は、止めた後に鳴り直さない）。
- コマ落ちで飛ぶことがあるので、時刻の条件は `obj.frame == 30` ではなく `obj.time >= 1` を案内する。

### 4.2 いつ鳴るか

| 場面 | 台本の音 |
|---|---|
| ゲームの演出画面（作者の下見 `preview=true` も） | 鳴る。クリック待ち・選択画面で止まっている間も鳴る |
| 会話の履歴を開く・「窓を隠す」 | 鳴っている音を一時停止。戻すと続き |
| 編集画面の下見で再生中（「シーン再生」の窓を使っている時も、下見の描画面が鳴らす） | 鳴る。一時停止で一時停止、再開で続き |
| 編集画面の下見で「マウスとキーを試す」が入（一時停止中） | 鳴る |
| 編集画面で時刻を動かす（停止中のつまみ・コマ送り） | 鳴らさない。鳴りかけは止める |
| 下見の再生速度が 1 倍でない・単独試聴中 | 鳴らさない（音の帯の今の扱いと同じ） |
| 書き出し（画像・連番・AVI）、小さい絵、診断、編集の枠の計算 | 鳴らさない。今の書き出しは動画に音を入れない |
| 戦闘中の演出 | この段では鳴らさない |

- 一時停止中（会話の一時停止）・編集画面で時刻を動かした時・速さが 1 倍でない時・単独試聴中は、「マウスとキーを試す」が入でも台本の音は鳴らさない／止める（表どおり）。
- 画面を出し直す `present()` の中の採時（末尾の `seek(0.0)`）では音を集めない（中断の再開も同じ）。
- 音量は、呼び出しの大きさ × 場面の音の設定の「効果音」× 下見の音量 ×（ゲームでは）プレイヤー設定の「効果音」。
- 時刻 0 に戻して最初から再生する時は、「呼び始め」の覚えを消す（また鳴る）。下見の編集の描き直しでは覚えを消さない。目印へ戻った時は、条件が一度外れてからまた成り立てば鳴る。
- **場面が変わっても、鳴りかけの短い音は最後まで鳴る**（覚えだけ消す）。演出を閉じる・下見で止めた状態のまま別の場面を開く時は止める。

### 4.3 知っておくこと（今の操作の決まりから来る制限）

- 左クリック・Enter などは「話を進める」と同じなので、クリック待ちで押すと、音が鳴って話も進む。
- 場面の最後の待ちを進めるクリックは、次の場面へ移るので台本に届かない（音は鳴らない）。
- 選択画面が使ったクリック・キーは台本に届かない（7a・7d の決まり）。

## 5. 作り方

### 5.1 `cutscene_script_sound.gd`（新規。画面の部品を持たない）

```gdscript
extends RefCounted

const BUNDLED := {"thunder": "res://assets/sounds/thunder.wav", "rumble": "res://assets/sounds/rumble.wav",
	"rain_loop": "res://assets/sounds/rain_loop.wav", "water_rush": "res://assets/sounds/water_rush.wav"}

static func use(sink: Variant, document := {}, outer := {}, scope := "") -> void  # sink は Array。null なら集めない。document＝採時中の場面、outer＝描画面の self.shot
static func hold() -> Variant                                       # 集めるのを一時止める（過去の時刻の採時）
static func restore(sink: Variant) -> void
static func collect(requests: Array, object_id: String) -> void     # ScriptControl.run から。sink が null なら何もしない
static func resolve(name: String, shot: Dictionary, outer := {}) -> String  # 3.1 の順。無ければ ""
```

`sink` に足す形：`{"op": "play" か "stop", "key": "道順|split_group か id|名前", "name": "thunder", "volume": 100.0, "pan": 0.0, "speed": 100.0, "shot": 辞書, "outer": 辞書}`。`stop` の名前なしは `name` が `""`。

`ScriptInput.use` と同じで、**何も入れていなければ鳴らない**。これで書き出し・小さい絵・診断・戦闘中の演出は自動で無音になる。

### 5.2 `cutscene_script_control.gd`

`sound.play`・`sound.stop` は Godot をその場で呼ばず、結果の `sounds` の並びに積む（`anchors`・`logs` と同じ）。`run` は、問題の無かった結果だけを `ScriptSound.collect` に渡す。

### 5.3 `cutscene_canvas.gd`

```gdscript
var script_sound := false                      # 台本の音を鳴らす画面だけ真
var script_sound_log: Array[Dictionary] = []   # 試験用。256 件まで
func set_script_sound(enabled: bool) -> void   # 偽にした時は鳴っている音を一時停止
func stop_script_sounds() -> void
func script_sound_count() -> int               # 鳴っている（一時停止中を含む）数
func script_sound_paused_count() -> int        # そのうち一時停止中の数（試験用）
func script_sound_gains() -> Array[float]      # 鳴っている音の実際の音量（試験用）
```

- `_sample_frame` で `ScriptInput.use` と同じ形に `ScriptSound.use` を前後で呼ぶ（`script_sound` が偽なら null）。
- `seek` の終わりに、集めた順に `stop` と `play` を実行する。`play` は前の回の鍵に無いものだけ。今回の鍵の集まりを次の回のために覚える。`script_sound` が偽の回は覚えを変えず、時刻が前の回と違えば全部止める。
- 鳴らす条件：`script_sound` が真・会話の一時停止でない・再生速度が 1 倍・単独試聴中でない。一時停止中は始めず覚えも変えない。速さ・単独試聴では止める。編集画面の下見（`editor_backdrop`）で再生していない時に時刻が変わった回は、鳴りかけを止め、呼び出しは覚えるだけで鳴らさない。
- 時刻 0 に戻した時（今の `clear_global` と同じ条件）と `present()`（`editor_backdrop` でない時）で覚えを消す。`present()` で `script_sound` が偽なら音も止める。`present()` の中の `seek(0.0)` では集めず、覚えも音も変えない。
- プレーヤーは帯の `_playing` とは別の辞書で持つ（`_sync_audio` が帯に無い id を止めるため）。左右は今の `_sync_audio_pan` の仕組みを使い、片づけは `_stop_audio` と共通の部品にする。素材の読み込みは今の `load_audio`。
- `pause_dialogue_audio` は台本の音も一時停止する。一時停止の理由は2つ（会話の一時停止、`script_sound` が偽）で、両方とも外れた時だけ再開する。一時停止中の音を「鳴り終わった」と数えない（Godot の版で `playing` の値が変わるので、自前の印で持つ）。
- `_exit_tree` で全部止める。
- `script_sound_log` の形：`{"op": "play" か "stop" か "skip", "name", "path", "volume", "pan", "speed", "reason", "gain"（play だけ）}`。`stop` は実際に何か止めた時だけ記録する。`skip` の `reason` は `"missing"`・`"long"`・`"limit"`。

### 5.4 画面の側

- `scenario_event_view.gd`：描画面を作る所で `_canvas.script_sound = true` を足すだけ。
- `cutscene_editor.gd`：`_render_time` と `_set_playing` で、`_canvas.set_script_sound(_playing or _preview_row.mouse.toggle.button_pressed)` を呼ぶ（数行だけ。行番号は #2794 の取り込み後に確かめる）。

### 5.5 持ち運び

- `scenario_assets.gd` の `export_folder`：今の `scripts/`（`.lua`）と同じやり方で、作品の `sounds/`（wav・ogg・mp3、下のフォルダは8段まで、リンクはたどらない）を丸ごと写す。写し元は作品の `<source_root>/sounds/` だけ。`source_root` が空（同梱の作品）の時は写さない（組み立てた版では `res://` を一覧できないため、同梱の `data/strategy/sounds` は写さない）。失敗した時の後片づけも同じ。
- 音の帯の素材は今も写るので、帯の名前で指す音はそのまま持ち運べる。
- `.gitignore` に `prototypes/*/data/strategy/sounds/` を足す（作者が手元で借りた音を置いても、リポジトリに入らないように）。
- 台本に直接書いた**画像**の名前が写らない問題（段階6の記録）は、この段では変えない。

### 5.6 保存・記録

作品・場面・中断セーブの形は**何も変えない**。鳴らした記録と「呼び始め」の覚えは保存しない。中断から再開した直後に条件が成り立っていれば、もう一度鳴る。

## 6. 小段

| 小段 | 中身 | 作業ブランチ | 依存 | 触るファイル | 担当 |
|---|---|---|---|---|---|
| 7e-1 | `sound`・鳴らす部分・ゲームの演出画面 | `claude/2673-stage7e1-script-sound` | —（#2795 は取り込み済み） | `cutscene_script_sound.gd`(+uid)、`cutscene_script_control.gd`、`cutscene_canvas.gd`、`cutscene_sample.gd`、`scenario_event_view.gd`、`cutscene_script_s7_sound_values.gd`、`cutscene_script_s7_sound_game.gd` | implementer → test-runner → reviewer |
| 7e-2 | 編集画面の下見 | `claude/2673-stage7e2-preview-sound` | 7e-1 の PR（#2794 は取り込み済み） | `cutscene_editor.gd`（数行）、`cutscene_script_s7_sound_preview.gd` | implementer → test-runner → reviewer |
| 7e-3 | 持ち運びで `sounds/` を写す | `claude/2673-stage7e3-portable-sound` | 7e-1 の PR | `scenario_assets.gd`、`.gitignore`、`cutscene_script_s7_sound_portable.gd` | implementer → test-runner → reviewer |

7e-2 と 7e-3 は触るファイルが分かれるので、並べて渡してよい。

開いている PR との重なり（2026-12-23）：`scenario_event_view.gd`（#2795）・`cutscene_editor.gd`（#2794）は取り込み済み。`cutscene_editor.gd` と `cutscene_canvas.gd` は #1477（途中）と重なるので、渡す前に確かめる。

## 7. 合格試験

音の装置は要らない。画面なしの Godot で動かし、`script_sound_log` と `script_sound_count()` の値で調べる。試験用の音は、一時フォルダに 5 秒ほどの WAV を作り（同梱の4つは4〜5秒）、`Assets.root` をそこへ向ける。結果は成功と失敗の数で報告する。

### 7e-1 `cutscene_script_s7_sound_values.gd`

1. `script_sound` が偽の描画面では、`sound.play` を含む文を描いても記録も音も無い。文の他の値（`obj.ox` など）は今までどおり効く。
2. 真の描画面で `sound.play("thunder")` を毎回呼ぶ文を10回描くと、`play` の記録は1件。
3. `if obj.time >= 1` の文：0.5 秒では0件、1.0・1.1・1.2 秒で1件。0.5 秒へ戻して 1.0 秒で2件目。
4. 写しで `input.key("z")` を押す→押し続ける→離す→押す、で `play` は2件。
5. 名前の探し方：帯の名前（有効・無効の両方）→その帯の素材の場所。`"a.wav"`→`sounds/a.wav`。`"thunder"`→同梱。帯の名前と同梱の名前が同じなら帯。
6. `"../a.wav"`・絶対の場所・`sounds/` に無いファイル・`.txt` は `skip`（missing）。31 秒の WAV は `skip`（long）。
7. 大きさ・左右・速さが記録に入る。範囲の外は丸め、数でない値は既定。
8. 同じ名前を6つの物が呼ぶと 5 件鳴り、1件は `skip`（limit）。違う名前を合わせて 33 件目は鳴らない。
9. 1回の文で違う名前を17個呼んでも受け付けは16件まで。同じ物＋同じ名前は何回呼んでも1件（2つの台本でも1件）。
10. `sound.stop("thunder")` で thunder だけ止まり、`sound.stop()` で台本の音が全部止まる。音の帯の音は止まらない。
11. `require` の部品とテキストの `<?…?>` からも呼べる。`obj.setanchor("sound", …)` は 0 を返す。
12. 文が誤りになった回は、その前に呼んだ `sound.play` も鳴らない。
13. 入れ子の場面の中の文でも1回鳴り、同じ場面を2つ並べると2件。
14. 残像・モーションブラーの過去の時刻では鳴らない。分割した帯の境目で鳴り直さない。
15. `present()` の中の採時では鳴らない。時刻 0 に戻すと覚えが消える。下見（`editor_backdrop`）の `present()` では覚えが残る。
16. 上限で鳴らなかった呼び出しは、空きができても鳴り直さない。
17. 音量の掛け算（呼び出し × 場面の「効果音」× 下見の音量）が `gain` と `script_sound_gains()` で読める。30秒で止まる。

### 7e-1 `cutscene_script_s7_sound_game.gd`

1. ゲームの演出画面で、クリック待ちの間にキーを押すと次のコマで `play` が1件。
2. 履歴を開く・「窓を隠す」で一時停止し（`script_sound_paused_count()`）、戻すと再開する（数が減らない）。
3. 次の場面へ移っても鳴りかけの音は残り、次の場面の同じ呼び出しはもう一度鳴る。画面を閉じると0になる。
4. `changed` で出る保存用の辞書の鍵が、実装前と同じ。
5. 回帰：段階6・7a〜7d の試験と `check_cutscene_audio_pan.gd` が全部通る。
6. プレイヤー設定の「効果音」が音量に掛かる。

### 7e-2 `cutscene_script_s7_sound_preview.gd`

1. 再生中は鳴る。一時停止で一時停止し、再開で続きになる。
2. 停止中に時刻を動かすと鳴らず、鳴りかけは止まる。
3. 「マウスとキーを試す」が入なら、停止中でもキーで鳴る。切にすると鳴らない。
4. 書き出しの描画（`cutscene_frame_render.gd`）では記録が無い。
5. 再生速度が 1 倍でない時は鳴らない。

### 7e-3 `cutscene_script_s7_sound_portable.gd`

1. 初めての持ち出しと、持ち出した作品からの再持ち出しの両方で、作品の `sounds/` の wav・ogg・mp3 が下のフォルダごと写る（同梱の `data/strategy/sounds` は写らない）。他の種類は写らない。`sounds/` が無ければ何も作らない。
2. 持ち出した作品を開くと、`sound.play("a.wav")` が写し先のファイルを指す。
3. 無効の音の帯の素材が `assets/` に写り、帯の名前で指せる。

## 8. やらないこと（後の段）

曲（BGM）の切り替え、繰り返し、逆再生（rikky_module の第6引数）、音の長さを返す関数、戦闘中の演出、ゲームの効果音の登録名（`data/audio` の `sounds`）を指すこと、書き出しの動画に音を入れること。

## 危ない所（独立レビューで見る）

- 同じ時刻の描き直し（画素の読み戻し・シェーダーの後回し・下見の描き直し）で二重に鳴らないか。
- 組み立てた版（exe）では、`res://` の音は取り込み済みの形（`.import`）になる。`res://data/strategy/sounds/` のファイルの読み込みがどちらの形でも動くか（7e-1）。一覧取りはしない。
- `export_presets.cfg` は wav・ogg を含むので、手元の `data/strategy/sounds/` に借りた音を置いたまま配布用の組み立てをすると、配布物に入る。配る前に確かめる。
- 独立点検の指摘（過去の時刻の採時、鍵、`present()`、帯の名前、一時停止、上限、長さ、持ち運び）は本文に反映済み。取り込み前のレビューで4章の決まりも一緒に見る。

## 9. 決めごと（6点とも A に作者決定 2026-12-23）

| # | 質問 | A（おすすめ） | ほかの案 | A を勧める理由 |
|---|---|---|---|---|
| 1 | 台本はどの音を指せる？ | 音の帯の名前、作品の `sounds/` のファイル、同梱の4つ | B：パソコンのどのファイルでも／C：音の帯の名前だけ | B は他人の PC で鳴らず、もらった作品が外のファイルを読めてしまう。C はファイルを置くだけで鳴らせない |
| 2 | 毎コマ呼ばれる台本で、鳴りっぱなしをどう防ぐ？ | 呼び始めた時だけ1回鳴る（同じ音は5つ、全部で32まで） | B：呼ぶたびに鳴る（書き手が「押した瞬間」を書く）／C：呼ぶたびに鳴るが0.1秒の間は無視 | 初心者がそのまま書いても連打にならない。B は1行の書き忘れで鳴りっぱなし |
| 3 | 下見や書き出しでは？ | 遊びと下見の再生中（と「マウスとキーを試す」）だけ。止めて時刻を動かす時と書き出しは無音 | B：時刻を動かすと鳴る／C：書き出しの動画に音を入れる仕組みも作る | B は編集中にうるさい。C は今の動画に音の仕組みが無く、大きな別の作業になる |
| 4 | BGM のような長い音は？ | 台本は30秒までの効果音を1回だけ。曲と繰り返しは音の帯で | B：「呼んでいる間だけ繰り返す」も作る／C：台本で BGM も切り替える | 帯で今もできる。B・C は止め忘れの決まりが増える。必要になったら足せる |
| 5 | 持ち運べる形にした時、台本で指したファイルは？ | 作品の `sounds/` を丸ごと写す（部品の `scripts/` と同じ） | B：今は写さず、帯の名前で指すよう案内する／C：台本を読んで使っている分だけ写す | 「配ったら鳴らない」を防げる。C は名前を組み立てる台本で取りこぼす |
| 6 | 場面が変わる時と、止め方は？ | 鳴りかけは最後まで鳴る。`sound.stop()` で止められる | B：場面が変わると全部止める／C：止める関数は作らない | B は決定音が途中で切れる。長くても30秒で終わる |
