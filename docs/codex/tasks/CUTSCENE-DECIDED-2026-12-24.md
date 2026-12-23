# 演出エディター：方針が決まった10件の仕様書（2026-12-24）

起点は本線 `prototypes-02-09` の `dfc74640`。行番号はこの時点の目安なので、関数名で探す。
対象の件：#1196 #1610 #1116 #1125 #1173 #1185 #1189 #1187 #629 #1389。

- 1件を1つの PR にする。順番は「実装順」の表のとおり。
- どの件もほぼ `cutscene_editor.gd` を触るので、同時に渡さない。前の PR が取り込まれてから、次を最新の本線で始める。
- パスは、書いていなければ `prototypes/09_strategy/scripts/strategy/` の中。

## 実装順

| 順 | 件 | 大きさ | 担当 | 先に終わっている必要がある PR |
|---|---|---|---|---|
| 1 | #1196 目印の自動 | 小 | implementer | なし |
| 2 | #1610 選んだ答えの条件 | 小 | implementer | なし |
| 3 | #1116 顔のキーをまとめて打つ | 小〜中 | implementer | なし |
| 4 | #1125 声から口のキー | 中 | implementer | 3（同じ場所にボタンを置く） |
| 5 | #1173 話し手の動き | 中 | implementer | なし |
| 6 | #1185 出演者の差し替え | 中 | implementer | なし |
| 7 | #1189 親を薄く重ねる | 中〜大 | implementer | なし |
| 8 | #1187 まとめて書き出し・取り込み | 大 | implementer | 6（差し替えの素材も運ぶ） |
| 9 | #629 部隊を動かす帯 | 大 | implementer（描画の確認は architect） | 5（同じ描画関数を触る） |
| 10 | #1389 A：C++ とバイナリ | 中 | architect またはビルド担当 | なし（1〜9と並べて進めてよい） |
| 11 | #1389 B：効果と設定欄 | 大 | implementer（`_sync_audio` は architect が確認） | 10 |

## 共通の決まり

- 保存の形は項目を足すだけ。項目が無ければ今までと同じ動き。初期値のままなら書き込まない。古い版への変換は作らない。
- 触らないファイル：`scenario_event_editor.gd`、`lua_author_reference.gd`、技・スキルエディター、`gimmick_view.gd`、`battle_view.gd`、`SConstruct`、本書。C++ は #1389 A だけ。
- 画面の言葉は、この仕様書の「」の中をそのまま使う。使えないボタンは `_action_state`（`cutscene_editor.gd` 13409）で止め、理由を出す。
- 変更は `_edit_view()` で前の状態を取り、`_changed("…", before)` を1回呼ぶ。1つの操作は「元に戻す」1回で全部戻る。
- 新しい画面と計算は、できるだけ新しいファイルに置く。`cutscene_editor.gd` に足すのは呼び出しの行だけにする。
- 試験は `prototypes/09_strategy/tests/` に置く。計算は `check_*.gd`、画面は `editor_*.gd`。`extends SceneTree`、成功と失敗の数を表示、失敗があれば終了コード1。
- Godot が自動で作る、関係の無い `.gd.uid` と `.import` は PR に入れない。
- 各 PR で、新しい試験・下に書いた既存試験・`tools/run_tests.ps1` の全部を回す。成功と失敗の数を `docs/codex/reports/` の報告書に書く。
- 既存試験の期待値は変えない。変えないと通らないときは、手を止めて報告する。
- 完了と言う前に、画面を開いて操作した画像を報告に付ける。

---

## 1. #1196 目印の「自動で進んでよい」

目的：台詞の無いクリック待ちも、オート中なら決めた秒数で進める。

データ（目印 `markers[]`、`kind` が `stop` の物だけ）：

```json
{"time": 2.0, "kind": "stop", "auto": true, "auto_wait": 3.0}
```

- `auto` が無い目印は、今までどおりクリックを待つ。
- 下見用の `preview_wait` とは別の項目。混ぜない。

変える所：
- `cutscene_sample.gd` `_marker_problem`（731）：`auto` は真偽値、`auto_wait` は 0〜60 の数。違えば日本語の理由を返す。
- `cutscene_editor.gd` `_make_marker_controls`（3781）：「目印…」の種類の行の下に、チェック「オートのときは自動で進む」と「待つ秒数」（初め 3.0、`_add_time_pair`）。クリック待ちの目印だけ出す。
- `_refresh_markers`（3892）：値を欄に写す。一覧の文字に「自動 3秒」を添える。
- `_change_marker_kind`（4069）：クリック待ち以外に変えたら `auto` と `auto_wait` を消す。
- `scenario_event_view.gd` `_process`（279〜302）：下の決まりで `_continue_shot()` を呼ぶ。
- `scenario_event_view.gd` `_show_current` の会話バー（770〜772）：`auto` の目印が1つでもあれば、台詞が無くてもオートのボタンを出す。

進む決まり：
- オートが入、選択画面が出ていない、親の場面の目印で止まっている、の全部を満たすときだけ。
- 止まってからの秒数（`_stop_state.waits`）が `auto_wait` 以上で進む。
- 台詞の待ちと同じ時刻なら、台詞の待ち秒数と `auto_wait` の長い方。
- 途中でオートを入れたら、止まり始めからの秒数で決める（台詞と同じ）。
- 選択画面は、どの設定でも自動で通り過ぎない。
- 既読送りと Ctrl の動きは変えない。保存と再開は既存の `waits` で続きから数える。
- 下見は `preview_wait` のまま。戦闘中の演出はオートのボタンが無いので手動のまま。

試験 `tests/check_cutscene_marker_auto.gd`、`tests/editor_cutscene_marker_auto.gd`：
- `auto` 無しは10秒たっても進まない。`auto` 3秒は 2.9秒で止まり、3.0秒で進む。
- オートが切なら進まない。選択画面と同じ時刻なら進まない。
- 台詞の待ち5秒と `auto_wait` 3秒なら5秒で進む。台詞だけの場面は今までどおり。
- 進んだとき、その目印の後の効果が2回起きない。
- 画面で設定→保存→再読込で同じ値。元に戻す1回で消える。型違い・範囲外は理由が出る。

今回やらない：子の演出の中の目印（子の待ちは #1141 で扱う）、戦闘中のオート。

---

## 2. #1610 選んだ答えを条件に入れる

目的：選択画面で選んだ答えを、文字を打たずに Lua の条件へ入れる。

動かす側は完成している。`choice_result("結果の名前")` は `scenario_event.gd`（17、805）にあり、結果の名前は `cutscene_choice_play.gd` `result_name`（83）で決まる。足りないのは一覧から選ぶ画面だけ。

この PR で作る物：
- 新規 `cutscene_choice_condition.gd`。どの画面からも呼べる部品にする。

```gdscript
static func choices(document: Dictionary) -> Array[Dictionary]   # [{result, title, scene, items:[{text, value}]}]
static func comparison(result: String, value: String) -> String  # choice_result("route") == "north"
static func insert_into(edit: TextEdit, result: String, value: String) -> void
```

- `choices` は、イベントの全場面から `kind: "choice"` の帯を集める。埋め込みの子の中も見る。同じ結果の名前は、場面名を添えて別々に並べる。
- `insert_into` は、欄が空なら `return ` を付けて入れる。文字があれば、選択範囲かカーソルの位置に比較の式だけを入れる。
- `"`、`\`、改行は Lua の文字として正しく逃がす。
- `cutscene_editor.gd` `_choice_settings`（8681）：答えごとの値の欄（`ChoiceItemValue`）の隣に「この答えの条件をコピー」。`return` 付きの文をクリップボードに入れ、「条件をコピーしました。イベントの「Lua条件」に貼り付けてください」と出す。結果の名前か値が空なら押せない。

下見・本番・保存の形は変えない。

残る部分（イベントエディターの担当に渡す）：
- `scenario_event_editor.gd` `_condition_editor`（1698）に「選んだ答えを入れる…」を1つ足し、`choices` の一覧から選んで `insert_into` を呼ぶ。
- 「条件を試す」に、選んだ答えの値を渡す欄を足す。
- この2つが済むまで #1610 は閉じない。

試験 `tests/check_cutscene_choice_condition.gd`、`tests/editor_cutscene_choice_condition.gd`：
- 作った文を `scenario_event.gd` の `evaluate_condition` に渡し、選んだ答えで真、別の答えで偽、未回答で偽。
- `"`・`\`・改行・日本語の値でも同じ。
- 空の欄、文字のある欄、範囲を選んだ欄の3通りで、正しい場所に入る。
- 埋め込みの子の選択画面も一覧に出る。名前が空の帯は帯の ID で出る。
- コピーのボタンで、期待した文がクリップボードに入る（画面なしの環境では作る文だけを確かめる）。

---

## 3. #1116 顔のキーをまとめて打つ

目的：向き・目・口などのキーを、1つの画面から1回で打つ。打った後は今までと同じ普通のキー。

保存の形は変えない。立ち絵の帯の `keys` に、今ある項目名のまま入れる（`cutscene_sample.gd` `CHANNELS.portrait` 224）。

- 新規 `cutscene_face_keys.gd`（キーを作る計算と小さな窓）。
- `cutscene_editor.gd` `_expression_parameter_settings`（9036）の近くに「顔のキーをまとめて打つ…」。

窓の中身。1行ごとに「打つ」のチェック、今の値、新しい値を並べる。
- 切り替わる物：向き `facing`、動き `clip`、表情 `expression`、口の形 `mouth`。
- 滑らかに変わる物（0〜100%）：視線 `gaze_*`、まばたき `blink_*`、口の開き `mouth_open_*`、作者が足した表情項目 `face_<id>_*`。
- 選択肢は `cutscene_canvas.gd` の `expression_options`・`mouth_options`・`expression_motion_options`（3923〜3944）から取る。素材に無い行は出さない。
- 下に「変化にかける時間（秒）」（初め 0）と「キーを打つ」。

打ち方：
- チェックした行だけ、再生位置に打つ。
- 滑らかに変わる物で時間が 0 より大きければ、再生位置に今の値、時間の後に新しい値の2つ。帯の終わりを越える分は帯の終わりに置く。
- 切り替わる物は、再生位置に補間なし（`step`）で1つ。
- 時刻は `_key_time`（12134）で帯の時刻に直す。同じ時刻に既にあるキーは置き換える。
- 再生位置が帯の外、帯がロック中、骨の無い絵のときは押せない。理由を出す。

下見・本番・待ち・シークは今のキーと同じ道を通るので、変更しない。

既にできている部分：「合成した立ち絵全体の外側の縁」は実装不要。`figure_outline_size`・`figure_outline_color` と `cutscene_canvas.gd` `_sync_outline`（2208）があり、`tests/editor_composite_outline.gd` で確かめている。

試験 `tests/check_cutscene_face_keys.gd`、`tests/editor_cutscene_face_keys.gd`：
- 3行だけチェックすると3項目だけにキーが入り、ほかの項目は変わらない。
- 時間 0 と 0.2秒で、キーの数・時刻・値・補間が期待どおり。0.1秒の位置で途中の値になる。
- 開始が 0 でない帯、分割した帯でも、再生位置に入る。
- 元に戻す1回で全部戻る。保存→再読込で同じ。打ったキーを1つだけ動かせる。
- 既存の `editor_composite_outline.gd` が通る。

今回やらない：複数の立ち絵へ同時に打つこと、束を名前付きで保存すること。

---

## 4. #1125 声の大きさから口のキーを打つ

目的：声の波形を見て、口を開ける・閉じるキーを自動で並べる。「あ・い・う」の判定はしない。

保存の形は変えない。立ち絵の `keys.mouth` に普通のキーを入れる。

- 新規 `cutscene_lip_sync.gd`（計算と窓）。計算は画面なしで動かす。

```gdscript
# 戻り値は [[声の中の秒, 開いているか], …]。最初の声から始まり、最後は必ず閉じる。
static func spans(peaks: PackedFloat32Array, seconds: float, level: float, min_seconds := 0.06) -> Array
```

- 「顔のキーをまとめて打つ…」の隣に「声から口のキーを打つ…」。

窓の中身：
- 「声」：この場面の台詞の声（テキスト帯の `voice`）と音声の帯の一覧。初めは、話し手の名前がこの立ち絵と同じ台詞。
- 「開いた口」「閉じた口」：素材の口の形から選ぶ。閉じた口は「基本の口」も選べる。
- 「声とみなす大きさ」：初め 10%。
- 打つ前に「キーを 24 個打ちます。今ある口のキー 6 個を置き換えます」のように数を出す。

計算の決まり：
- 波形は `cutscene_waveform.gd` を使う。`advance()` を少しずつ呼び、画面を止めない。「やめる」で中断できる。
- 決めた大きさ以上で開き、その 60% を下回ったら閉じる。0.06秒より短い開閉はまとめる。
- 刻みは 1/30秒。波形は最大1024列なので、約34秒より長い声は「長い声なので、口の動きが粗くなります」と出す。
- 音声の帯は、開始位置・素材の途中から使う設定・再生速度を入れた時刻にする（`Cuts._media_time` と同じ決まり）。
- 立ち絵の帯の範囲だけに打つ。声の範囲にある口のキーは置き換え、外のキーは残す。
- 声の途中にクリック待ちがあれば、待ちの直前で口を閉じる。声は待ちの間も進むが、キーは止まるため。「クリック待ちより後の声には口が合いません」と出す。
- 読めない形式は、`cutscene_waveform.gd` の理由をそのまま出す。口の形が無い素材は押せない。
- 声の素材を変えても自動では打ち直さない。もう一度ボタンを押す。

試験 `tests/check_cutscene_lip_sync.gd`、`tests/editor_cutscene_lip_sync.gd`（音は試験の中で PCM の WAV を作る）：
- 無音0.5秒・音0.5秒・無音0.5秒で、開くキーが0.5秒、閉じるキーが1.0秒（誤差は1刻み）。
- 全部無音なら開くキーは0個。音のまま終わる声でも、最後に閉じる。
- 境目の大きさで細かく揺れる音でも、0.06秒より短い開閉ができない。
- 途中から使う音、2倍速の音、開始が 0 でない立ち絵で時刻が合う。
- 声の範囲の外のキーが残る。元に戻す1回で全部戻る。保存→再読込で同じ。
- 途中のクリック待ちで口が閉じる。中断しても作品が変わらない。

今回やらない：母音の判定、待ちをまたぐ口合わせ、再生中の自動計算。

---

## 5. #1173 台詞に合わせた話し手の動き

目的：台詞が出たとき、話し手の動きを1回だけ再生する。

データ（テキスト帯の直下）：

```json
{"kind": "text", "speaker": "灯", "line_motion": {"portrait": "p1", "clip": "nod"}}
```

変える所：
- `cutscene_editor.gd` `_text_settings`（8520）：「表情：」の近くに「話し手の動き」（初め「なし」、選択肢は素材の動き）と「動かす立ち絵」。立ち絵の初めの値は、名前が話し手と同じ帯。
- `cutscene_sample.gd` `_text_object_problem`（2662）：`line_motion` は辞書、`portrait` と `clip` は文字。
- `cutscene_sample.gd` `sample`（1258〜1305）：表情を集める所と同じやり方で、今出ている台詞の動きを集め、立ち絵の姿に `line_motion: {"clip": …, "seconds": …}` を入れる。
- `cutscene_sample.gd` `expression_axes`（1111）：任意の引数で動きの一覧を受け、長さの間だけ動きを重ねる。
- 呼ぶ側は `cutscene_canvas.gd` `_draw_portrait`（3951）と `cutscene_object_geometry.gd`（232）。両方を同じ決まりにして、絵と選択枠をずらさない。

動きの決まり：
- 秒数は、台詞の声と同じ経過秒（`_sample_text` の声の位置と同じ計算）。クリック待ちの間も最後まで動く。
- 長さを過ぎたら元の姿勢。くり返しの動きも1回だけ。
- 分割した立ち絵は、台詞の表情と同じ照合（`_dialogue_pose_expression` 1243）で同じ人物に効かせる。
- 台詞が重なったら、後から出た台詞が勝つ。
- 台詞を送ったら動きも終わる。戻る・飛ぶ・シークでは、その時刻の姿勢を計算で出す。
- 動きや立ち絵が見つからないときは、設定欄に理由を出す。本番は動きなしで進める。止めない。

試験 `tests/check_cutscene_line_motion.gd`、`tests/editor_cutscene_line_motion.gd`：
- 0秒・途中・長さの後で、期待した姿勢になる。くり返しの動きが2周目に入らない。
- クリック待ちで台本の時刻が止まっていても動く。シークで来ても同じ姿勢。
- 同じ人物の2つの台詞で、それぞれ最初から1回。
- 項目の無い古い場面は、姿の値が変更前と同じ。
- 無い動き・消した立ち絵で、理由が出て本番が進む。保存→再読込、元に戻すで同じ。
- 本番の画面（`scenario_event_view.gd`）で絵が変わる。

今回やらない・残る部分：
- 場面を使わない簡易の「会話」は、イベントエディター側なので対象外。
- 骨に付けた粒子は、この動きには付いて行かない。設定欄に一言書く。

---

## 6. #1185 呼び出す側での出演者の差し替え

目的：同じ会話の場面を、話し手の絵だけ変えて何度も使う。1回の呼び出しで1役まで。

データ（`shot_ref` を持つシーン帯の直下）：

```json
{"kind": "composition", "shot_ref": {"event": "talk", "node": "s1"},
 "cast": {"from": "p1", "source": "res://library/共通/motions/workshop_spearman/motion.json"}}
```

- `from` は、参照している場面の立ち絵の帯の ID。その帯と同じ素材を使う立ち絵の帯は、全部差し替える（分割した帯も揃うように）。
- `shot_ref` の中には入れない。中の項目数を検査しているため。

変える所：
- 新規 `cutscene_cast.gd`：差し替えと、足りない物の一覧を作る計算。

```gdscript
static func apply(tracks: Array, cast: Dictionary) -> void
static func missing(tracks: Array, cast: Dictionary, rig: Dictionary) -> PackedStringArray  # 「動き「お辞儀」がありません」
```

- `cutscene_composition.gd` `_expand`（433）と `_expand_track`（477）：子を写した後に `apply` を呼ぶ。元の場面は書き換えない。展開した結果に `cast` を残さない。
- `cutscene_sample.gd` `_composition_problem`（994）：`cast` は辞書、`from` と `source` は文字。`shot_ref` の無い帯に付いていたら理由を返す。
- `cutscene_editor.gd` `_composition_settings`（11672）：「出演者の差し替え」の欄。「差し替える立ち絵」、「代わりの素材を選ぶ…」、「差し替えをやめる」。
- `scenario_assets.gd` `_shot_fields`（1238）：`cast.source` を作品の素材に数える（素材の一覧・書き出し・置き場所の変更で漏らさない）。

決まり：
- 足りない動き・表情・口は、欄に全部並べる。無い名前は素材の基本の姿で出す。別の人物には変えない。
- `from` の帯が無くなったら「差し替える立ち絵が見つかりません」と出し、元の出演者で出す。
- 差し替えは直下の子だけ。孫の場面には効かない。
- 下見も本番も `Composition.resolve` を通るので、両方に効く。待ち・シークは変わらない。
- 戦闘の `battle_cutscene.gd` の出演者決めは変えない。

試験 `tests/check_cutscene_cast.gd`、`tests/editor_cutscene_cast.gd`：
- 同じ子を2回置き、片方だけ差し替える。もう片方と元の場面は変わらない。
- 分割した話し手の全部の帯が変わる。別の人物の帯は変わらない。
- 足りない動き・表情・口が全部並ぶ。無い `from` で止まらず、理由が出る。
- 作品の書き出しに差し替えの素材が入り、別の場所で開いても出る。
- 本番の画面で絵が変わる。保存→再読込、元に戻すで同じ。`cast` 無しは変更前と同じ結果。

今回やらない：2役以上、名前・声・台詞の差し替え、孫への引き継ぎ。

---

## 7. #1189 子の編集中に親を薄く重ねる

目的：子の場面を直しながら、親の中でどう見えるかを薄い絵で確かめる。

作品には何も保存しない。

画面：
- 下見の操作の列（`cutscene_preview_row.gd`、「配置の目安」の隣）に切り替え「親を薄く重ねる」。
- 入のとき、「どの親か」の選択と「親「橋の場面」・親の 1.20 秒」の表示を出す。
- 親が無い場面では押せない。「この場面を使っている親がありません」と出す。

どの親か：
- 埋め込みの子に入ったときは、`cutscene_scene_navigation.gd` の `parents` の最後の1つ。
- 参照された子を開いたときは、作品の中から、この場面を `shot_ref` で使う帯を全部探して並べる。直前に選んでいた帯があれば、それを初めの選択にする。

新規 `cutscene_parent_overlay.gd`：
- 親の時刻は、帯の開始と素材の開始位置から出す（`Cuts.composition_window` 2888 の値を使う）。くり返す帯は最初の1周。
- 親を別の見えない画面（SubViewport、背景は透明）に描く。親からは、いま編集している子の帯を外す。
- 子の置き場所（`placement`）の逆の変形を掛け、子の画面に合わせる。大きさ0などで逆が作れないときは隠し、理由を出す。
- 絵は2枚。子より手前の物は濃さ 0.55、奥の物は 0.25。編集中の下見の上に重ねる。マウスの操作は受けない。
- 音は鳴らさない。親と子が変わっていないときは描き直さない。

時刻の決まり：
- 子を再生・シークすると、親の絵も同じ時刻に動く。
- 親で使われない時刻は隠し、「この時刻は親では使われていません（子の 0.50〜2.00 秒が出ます）」と出す。再生位置を勝手に動かさない。
- 別の場面を開いたら切に戻す。書き出しの画像と動画には入れない。

足す行は `cutscene_editor.gd` の `edit_shot`（3278）、`_render_time`（3735）、`_changed`（13185）からの呼び出しと、`cutscene_preview_stage.gd` の重ねる場所だけにする。

試験 `tests/check_cutscene_parent_overlay.gd`、`tests/editor_cutscene_parent_overlay.gd`：
- 親の帯が2秒開始、子の1秒から使う設定で、子の1.5秒が親の2.5秒になる。
- 位置・拡大・回転のある子で、親の目印の点が計算した位置に出る（画素で確認）。
- 手前と奥の物が別の濃さで出る。子の帯自身が二重に出ない。
- 使われない時刻・大きさ0で隠れ、理由が出る。同じ子を2回使う親で、選び替えると時刻が変わる。
- 入・切で作品の JSON・履歴・未保存の印が変わらない。書き出しの画像が入・切で同じ。
- 場面を移ると切に戻り、画面の部品が残らない。

今回やらない：2段以上の親、速度変更や時間制御の付いた帯、親のクリック待ちに合わせること。どれも「この帯では重ねられません」と理由を出す。

---

## 8. #1187 演出をまとめて書き出し・取り込み

目的：親の場面を、使っている子・孫と素材ごと1つのフォルダーにして、別の作品へ移す。

フォルダーの中身：

```text
橋の場面/
  シナリオ.json
  assets/…
```

```json
{"cutscene_pack": 1, "events": [{"id": "pack", "name": "橋の場面", "start": "s1", "nodes": [
  {"id": "s1", "kind": "shot", "title": "橋の場面", "shot": {}, "next": "s2"},
  {"id": "s2", "kind": "shot", "title": "灯火", "shot": {}, "next": "end"},
  {"id": "end", "kind": "end", "text": ""}]}]}
```

`s1` が選んだ親。`shot_ref` はこの中の番号に書き換える。

新規 `cutscene_scene_package.gd`。計算と書き込みを置き、窓は呼び出すだけにする。

```gdscript
static func collect(project: Dictionary, origin: Dictionary) -> Dictionary  # {payload, scenes, assets, problem}
static func write(folder: String, collected: Dictionary) -> String          # 空なら成功
static func read(folder: String) -> Dictionary                              # {payload, problem}
static func merge(project: Dictionary, payload: Dictionary) -> Dictionary   # {event, problem}
```

書き出し：
- 親から `shot_ref` を順にたどる。埋め込みの子の中も見る。同じ子は1つにまとめる。関係の無い場面と `editor_scenes` は入れない。
- 素材は `scenario_assets.gd` `export_folder`（34）で写す。同じ名前で中身の違う素材は、別の名前で両方入る。
- Lua は持ち出さない。`export_folder` に「スクリプトを写さない」任意の引数を足す。
- 始める前に、入れる場面と素材の一覧を見せる。
- 参照の輪、無い場面、無い素材、写せない素材（モデルファイルなど）、絶対パスが残る物があれば、名前を出して中止する。途中のフォルダーは残さない。

取り込み：
- 形を検査し、素材を `user://cutscene_packs/<新しいID>/assets` に写す。
- 新しいイベント ID（`pack_` と8桁）を作り、`shot_ref` を付け替える。今ある ID と重なったら作り直す。
- `scenario_event.gd` の `validate` を通ってから、作品にイベントを1つ足す。きっかけの条件は付けないので、勝手には始まらない。
- 今の場面の再生位置に、取り込んだ親のシーン帯を1つ置く。元に戻すと帯が消える。足したイベントは残ることを画面に書く。
- 失敗・取り消しでは、作品も写した素材も元のまま。
- フォルダーの外を指すパス（`../`、絶対パス）は受け付けない。

画面：カットエディターの「ファイル」メニューに「演出をまとめて書き出す…」「まとめた演出を取り込む…」。`cutscene_main_menu.json`・`cutscene_main_menu.gd`（135、261）を使う。今ある `.vscene` は素材を写さない別の物なので、そのまま残す。

残る部分：取り込んだイベントは、イベントエディターの一覧では、イベントを選び直したときに出る。一覧をすぐ更新する仕事はイベントエディターの担当に渡す。

試験 `tests/check_cutscene_scene_package.gd`、`tests/editor_cutscene_scene_package.gd`：
- 親・子・孫で共有する緑の `same.png` は1つ、別フォルダーの青い `same.png` は別に入る。関係の無い赤は入らない。
- 書き出した後、元の素材を消しても、別の作品に取り込んで絵が出る。
- 取り込み先に同じ ID の場面があっても、どちらも変わらない。2回取り込むと別の2つになる。
- 同じ子を2回使う親で、子は1つ。差し替えの素材（#1185）も入る。
- 輪・無い子・無い素材・壊れた JSON・`../` で中止し、作品とディスクに残り物が無い。
- 取り込み→作品を保存→再読込→本番で再生できる。

今回やらない：zip の1ファイル化、Lua の持ち出し、取り込んだ物の更新、一部の子だけの選択。

---

## 9. #629 部隊を動かす帯（見た目だけ）

目的：演出の中で、部隊が並んで歩く絵を1つの帯で作る。戦闘の計算には触れない。

データ（立ち絵の帯の直下）：

```json
{"kind": "portrait", "source": "…/motion.json",
 "troop": {"count": 12, "columns": 4, "gap_x": 48, "gap_y": 24, "stand": "idle", "move": "walk", "auto_face": true}}
```

- `troop` が無ければ、今までの立ち絵。人数は1〜64、列は1〜16、間隔は0〜500。

変える所：
- 新規 `cutscene_troop.gd`：並びの位置、描く順、動いているか、向きの計算。画面なしで動かす。

```gdscript
static func members(troop: Dictionary) -> PackedVector2Array  # 奥の列から手前の順
static func state(track: Dictionary, at: float) -> Dictionary  # {moving, facing, mirror, seconds}
```

- `cutscene_canvas.gd` `_draw_portrait`（3951）：`troop` があれば人数分描く。素材の読み込みは1回。
- `cutscene_object_geometry.gd`（232 の近く）：選択枠は部隊全体を囲む。
- `cutscene_canvas.gd` の、立ち絵を時計で描き直すかを決める関数と、効果用に描く面の大きさ：部隊のときも正しくする。
- `cutscene_sample.gd`：`troop` の型と範囲の検査。
- `cutscene_editor.gd`：立ち絵の設定に「部隊として並べる」のチェックと、「人数」「列の数」「横の間隔」「縦の間隔」「止まっているときの動き」「歩くときの動き」「進む向きに合わせる」。

動きの決まり：
- 場所は、今ある X・Y のキーで動かす。帯の本体とキーの編集は立ち絵と同じ。
- X・Y が変わっている間は「歩くときの動き」、止まったら「止まっているときの動き」。前後 1/60秒の位置で判断する。
- 向きは `RigBattleView` の `pose_facing`・`pose_mirror` と同じ決まり。止まったら最後の向きを残す。向きのキーがあれば、そちらを使う。
- 歩きの足並みは、並びの番号で少しずらす。乱数は使わない。シークしても同じ絵になる。
- クリック待ちで台本の時刻が止まれば、場所は止まる。止まっているときの動きは続く。
- 骨の無い絵も並べられる。その場合、動きの2つの欄は止める。
- 戦場に置く設定（`cutscene_placement: "world"`）は今の仕組みのまま使える。

既にある物（作らない）：カメラを動かす・回す帯は「カメラ制御」、場面の切り替えの見せ方は「シーンチェンジ」がある。

残る部分（この PR ではしない）：
- 戦場に本当に置いた部隊を、演出の間だけ動かす・隠すこと。`battle_view.gd` と C++ の描画に入る必要があり、Dot の担当範囲と重なる。
- 名前付きの地点・配置区域を行き先に選ぶこと。`gimmick_view.gd` に入る必要がある。
- この2つを別の Issue に分けて #629 からリンクする。#629 は閉じない。

試験 `tests/check_cutscene_troop.gd`、`tests/editor_cutscene_troop.gd`：
- 12人4列で12の位置が決まり、奥から順に並ぶ。端数の列も数が合う。
- 動く区間・止まる区間・4方向で、動きと向きが期待どおり。前から再生してもシークしても同じ。
- 人数1で、`troop` 無しの立ち絵と同じ絵。`troop` 無しは変更前と同じ絵。
- 64人で、選択枠が全員を囲む。影・縁・透明度の効果が部隊全体に効く。
- 戦闘の状態の値が、演出の前後で同じ。`check_determinism.gd` の値が変わらない。
- 保存→再読込、元に戻す、本番の画面で確認。

---

## 10. #1389 声・効果音のエコー・残響・音の高さ

下書き PR #1477（枝 `codex/1389-cutscene-native-audio-fx`、`a1d1e79b`）を調べた結果：
- 使える：C++ の計算と接続（`audio_engine.*`、`audio_native.*` の `CutsceneAudioEffectNative.configure(effects, sample_rate)`、`register_types.cpp`、`tools/godot_cpp_build_profile.json`、CI の `native.yml`）。今の本線にそのまま合わさる。試験442行も土台に使える。
- 足りない：設定する画面が無い。Windows の DLL は古く、作り直しが必要。Linux の `.so` も作り直す。
- ぶつかる：`cutscene_canvas.gd` と `cutscene_editor.gd`。本線に後から入ったモノラルと左右の定位（`_sync_audio` 4357、`_sync_audio_pan` 4403）に合わせて、手で移す。枝をそのまま取り込まない。
- Godot に元からあるエコー等の部品は使わない。Issue が、作ってある C++ の再利用を求めているため。

### A：C++ とバイナリ（architect またはビルド担当）

- 上の「使える」ファイルだけを新しい枝へ移し、Windows と Linux の両方を作り直す。`SConstruct` は変えない。
- 新しいクラスが読めること、`check_cutscene_native_audio_effects.gd` の C++ の部分、照合の7本（`check_determinism`・`check_switch`・`check_strategy`・`check_climb`・`check_effects`・`check_terrain_effects`・`check_move_types`）を回す。照合値が両方の OS で変わらないこと。
- 手順は `docs/claude/build-and-test.md`。独立レビューを通す。

### B：効果と設定欄

データは、今の「音声フィルタ効果」と同じ形。下書きの `audio_effects` という欄は使わない。

```json
{"attached_effects": [
  {"kind": "audio_effect_band", "enabled": true, "filter_name": "エコー", "filter_options": {},
   "properties": {"own_echo_01": 0.30, "own_echo_02": 35, "own_echo_03": 40}}]}
```

作るときは `cutscene_filter_objects.gd` の `initialize` を使う。今ある効果には項目を足さない。項目の数を検査しているので、古い作品が開けなくなる。

| 効果の名前 | 欄 | 範囲 | 初め |
|---|---|---|---|
| エコー | 間隔（秒） | 0.01〜2.00 | 0.30 |
| エコー | くり返し（%） | 0〜90 | 35 |
| エコー | 大きさ（%） | 0〜100 | 40 |
| 残響 | 部屋の広さ（%） | 0〜100 | 50 |
| 残響 | 響きのやわらかさ（%） | 0〜100 | 50 |
| 残響 | 大きさ（%） | 0〜100 | 30 |
| 音の高さ | 高さ（半音） | -24〜24（1きざみ） | 0 |

元の声の大きさ（C++ の `dry`）は1のままにする。残響の左右の広がりは1で固定。

変える所：
- `cutscene_filter_fields.gd`（NUMBERS、ROWS 527 の近く）、`cutscene_filter_objects.gd` `kind_for`（21）、`cutscene_audio_effects.gd`（TITLES、`apply`）：3つの効果を足し、姿の `audio_chain` に順番どおり並べる。
- `cutscene_blank_menu.json`（「音声効果」の2か所）、`cutscene_object_catalog.json`：名前を足す。
- `cutscene_sample.gd` `_mix_audio_gain`（1672）：グループ制御（音声）とオーディオバッファの分もつなぐ。
- `cutscene_sample.gd` `_filter_item`（1840）：3つの効果はキーで変えない。値を変えるたびに響きが切れるため。欄に「この値は途中で変えられません」と書く。
- `cutscene_canvas.gd` `_sync_audio`・`_sync_audio_pan`：帯ごとの音の通り道に効果をつなぐ。順番は、効果→モノラル→左右の定位。効果の無い帯は今の道のまま。
- `cutscene_canvas.gd` `seek`：任意の引数 `seek_audio := false` を足す。`cutscene_editor.gd` の `seek`（3710）と選択後のジャンプだけ真にする。

鳴らし方の決まり：
- 効果は書いた順にかける。1つの帯に最大16個。0のままの「音の高さ」は通さない。
- 下見と本番は同じ `cutscene_canvas.gd` を通す。
- 一時停止で響きも止まる。シーク・飛ばし・場面の終わりでは前の響きを残さない。作った通り道は必ず片付ける。
- クリック待ちの間は、今の音声と同じ扱い。
- 帯の終わりで音は終わる。響きを残したいときは帯を長くする。欄に一言書く。
- C++ の部品が無い・用意できないときは、元の音で鳴らし「音の効果を使えないため、元の音で鳴らしています」を1回だけ出す。

試験 `tests/check_cutscene_native_audio_effects.gd`（枝の物を直して使う）、`tests/editor_cutscene_audio_fx.gd`：
- 短い音で、エコーの2回目が決めた秒数に出る。残響で音の後に響きが残る。高さ12で周波数が約2倍、-12で約半分。
- 順番を入れ替えると結果が変わる。2本の帯の効果が混ざらない。
- モノラル・左右の定位・音量と一緒に使える。効果の無い帯の音は変更前と同じ。
- 再生・停止・シークを100回くり返しても、音の通り道の数が元に戻る。シーク後に前の響きが出ない。
- 部品が無い状態で、元の音が鳴り、場面が最後まで進む。
- 古い作品の音声フィルタ効果がそのまま開ける。欄で設定→保存→再読込→本番で同じ値。
- 作者かレビュー担当が、下見と本番の音を1回ずつ耳で確かめる。

今回やらない：台詞の `voice` 欄の声への効果（声を音声の帯に置けば使える）、値を途中で変えること、スクリプトの `getaudio` への反映。台詞の `voice` への対応は、残る部分として #1389 に書く。

---

## implementer に任せられない・この範囲では終わらない物

| 件 | 部分 | 渡す先 |
|---|---|---|
| #1389 A | C++ と DLL・`.so` の作り直し、照合値 | architect またはビルド担当 |
| #1389 B | `_sync_audio` の移し替え。implementer が書き、確認は必須 | architect と reviewer |
| #1610 | 「Lua条件」の欄に入れるボタンと「条件を試す」の値 | イベントエディターの担当 |
| #1187 | 取り込んだイベントを一覧にすぐ出すこと | イベントエディターの担当 |
| #1173 | 簡易の「会話」での動き | イベントエディターの担当 |
| #629 | 戦場に置いた本物の部隊、地点・区域への移動 | Dot か戦闘表示の担当 |

#1116 の「合成全体の縁」だけは実装不要。ほかの9件と #1116 のキーの束は、実装が必要。

## レビューと完了

- PR ごとに、書いた担当とは別の reviewer が、差分・試験の数・画面の画像を確かめる。
- 取り込みは、作者か、名前を指定された担当だけ。
- Issue を閉じるのは、受け入れ条件が全部済んだときだけ。「残る部分」がある件は、済んだ所と残りをコメントして開けておく。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_geometry.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_composition.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_navigation.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_row.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_stage.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.json
allow: prototypes/09_strategy/scripts/strategy/cutscene_file_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.json
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_catalog.json
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_fields.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_objects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_audio_effects.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_choice_condition.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_marker_auto.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_line_motion.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_face_keys.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_lip_sync.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_cast.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_parent_overlay.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_package.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_troop.gd
allow: prototypes/09_strategy/tests/
allow: docs/codex/reports/
```

`scenario_event_view.gd` は #1196 だけ、`scenario_assets.gd` は #1185 と #1187 だけが触る。#1389 A の C++・バイナリ・CI のファイルは、担当を決めるときに #228 へ別に書く。
