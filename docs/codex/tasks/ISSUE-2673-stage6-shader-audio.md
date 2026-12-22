# #2673 段階6：残りの関数（シェーダー・音の読み取り・部品の読み込み）と、場面切替・カメラ制御のスクリプト

親 Issue：#2673（AviUtl2 のスクリプト関数を全部そろえる）。作者決定（2026-12-20）：AviUtl2 のスクリプトの中身を貼れば大体動く形にする。完全一致は求めない（乱数や細かい画素の差を解析して合わせることはしない）。
前提：段階5（`ISSUE-2673-stage5-header-anchor.md`、5a〜5f）が本線に入っていること。土台は段階2の描画リストと版、段階2e の `Assets.resolve`（読める場所の決まり）、段階3の画素の関数と読み戻し、段階4の効果の回、段階5の頭書きと `script_values`。

AviUtl2 本体・説明書・解析資料の文章やコードはリポジトリに入れない。以下は説明書（lua.txt）と付属の台本の動きを読んで、こちらの言葉で書いた仕様。説明書に書かれていない所を近い形で決めた所は「推測」と書く。

担当・作業ブランチ・PR は小段ごとに #228 に記録する。
**8章の判断は作者が 2026-12-22 に 10点ともおすすめ（A）に決めた。本文は A の書き方。** 競合確認（2026-12-22）：開いている PR で `bridge.gd`・`strategy_map_editor.gd`・`cutscene_script_assets.gd`・`cutscene_object_motion_effects.gd` などを触るものは無い。未対応の穴：持ち出しは、文の中にファイル名で書いただけの画像・音を写さない（別の判断が要る。段階6の後で扱う）。

```scope
allow: docs/codex/tasks/ISSUE-2673-stage6-shader-audio.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_require.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_require.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_audio.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_audio.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_shader.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_shader.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_root.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_root.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_assets.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_motion_effects.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/scripts/bridge.gd
allow: prototypes/09_strategy/shaders/cutscene_script_user*.gdshader*
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_control.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_render.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_settings_rows.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_options.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_fields.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_filter_chain.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_camera_control.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_menu.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_catalog.json
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.json
allow: prototypes/09_strategy/data/system/settings.json
allow: prototypes/09_strategy/tests/cutscene_script_s6_*.gd
allow: prototypes/09_strategy/tests/cutscene_script_s6_*.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/scripts/audio/**
deny: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
deny: prototypes/09_strategy/project.godot
deny: prototypes/09_strategy/tests/cutscene_script_control_api.gd
deny: prototypes/09_strategy/tests/cutscene_script_control_draw.gd
deny: prototypes/09_strategy/tests/cutscene_script_s2_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s3_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s4_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s5_*.gd
```

上の scope は段階6全体の合計。各小段の PR では、その小段の「触るファイル」にあるものだけを変える（独立レビューで確かめる）。`cutscene_script_control.gd` はほぼ全部の小段が触るので、**小段は並べて動かさない**。

---

## 1. 今の実装状況（2026-12-22、段階5まで）

| 関数・機能 | 今 | 段階6 |
|---|---|---|
| `obj.getaudio` | 何もしない（noop） | 6b |
| `require` | 文から見えない。呼ぶと誤りになり、**文全体が何もしない** | 6a |
| `obj.pixelshader` | 関数が無い（同上） | 6d |
| `obj.computeshader` | 関数が無い（同上） | 6e |
| `--[[pixelshader@…]]`・`--[[computeshader@…]]` | 注釈として読み飛ばす（動かない） | 6c（扱いを決める） |
| `obj.module`（.mod2） | 関数が無い | 6a（nil を返してログ。中身は作らない） |
| `obj.getvalue("scenechange")` | いつも 0 | 6f |
| 場面切替のスクリプト（.scn2） | 無い | 6f |
| カメラ制御のスクリプト（.cam2） | 無い。`getoption("camera_param")` は固定の値、`setoption` は覚えるだけでカメラは動かない | 6g |
| `obj.filter` | 何もしない（古い名前。説明書に無い） | 触らない |
| `obj.data` | nil, 0 | やらない |
| `obj.getpoint`・`getoption("track_mode")`、移動方法のスクリプト（.tra2） | 固定の値 | やらない（判断10） |
| `--filter`（フィルタオブジェクト用） | 読み飛ばす | やらない（別 Issue） |
| その他の obj.*（effect・draw・drawpoly・load・copybuffer・画素・setanchor など） | 段階1〜5で実装済み | 触らない |

---

## 2. 用語

- **シェーダー**：画面の画素1つ1つの色を、グラフィックボード（GPU）で計算する短いプログラム。AviUtl2 は HLSL、Godot は「Godot のシェーダー言語」で、書き方が似ているが別物。
- **shader の区切り**：文の中の `--[[shader@名前:` 〜 `]]`。Lua にとってはただの注釈。
- **audiobuffer**：説明書で「編集中の音」を指すファイル名。この作品では「今の場面の音の帯を混ぜたもの」。
- **部品（モジュール）**：`require` で読む別ファイルの Lua。
- **作品のフォルダ**：`Assets.root`（開いている作品で切り替える。3.2）。読むファイルの判断は必ず `Assets.resolve` を通す。
- **持ち出し**：`scenario_assets.gd` の「作品と一緒に書き出す」。

---

## 3. 作り方の設計

### 3.1 部品の分け方

| 部品 | 役目 |
|---|---|
| `cutscene_script_require.gd`（新規、static） | 部品の名前を確かめて、文字を読んで返す |
| `cutscene_script_root.gd`（新規、static） | 今開いている作品に合わせて `Assets.root`（作品のフォルダ）を切り替える |
| `cutscene_script_audio.gd`（新規、static） | 音をデコードし、波形・周波数を返す |
| `cutscene_script_shader.gd`（新規、static） | shader の区切りを読み、安全を確かめ、Godot のシェーダーを組み立てる。止める判断（設定・固まった記録）も持つ |
| `cutscene_script_control.gd` | Lua の `require`・`obj.getaudio`・`obj.pixelshader`・`obj.computeshader`、場面切替・カメラ制御の呼び口 |
| `cutscene_script_render.gd` | 描画リストの `"shader"` の命令を描く |

どれも Lua はファイルにも GPU にも直接触らず、Godot の関数（Callable）に頼む（段階2・3と同じ形）。新しい部品は `cutscene_canvas.gd`・`cutscene_sample.gd` を preload せず、要る時に `load()` する（循環を避ける）。

### 3.2 require（6a）

**作品のフォルダを誰が切り替えるか（6a で作る。今の `Assets.root` は `res://data/strategy` のままで、試験以外に書き換える所が無い）**

- 作品のフォルダ＝持ち出し作品（`portable_assets` が 1 の作品）を開いている時はその JSON があるフォルダ、それ以外は `res://data/strategy`。
- `cutscene_script_root.gd` が `Assets.root` を書き換える。実際に値が変わる時は `Assets.clear()` で記憶も空にする。呼び口は2つ。
  - 遊ぶ時（試遊を含む）：`bridge.gd` の `core` に setter を付け、`set_play(String(core.portable_work.get("path", "")).get_base_dir())`。`core` が null・`portable_work` が空なら `res://data/strategy`。今の代入箇所（`strategy_main.gd`・`bridge.gd`・`main.gd`・`game_launcher.gd`）はすべて `Bridge.core` を通り、`portable_work` は代入の前に入っているので、ほかのファイルは変えない。
  - 制作中：`strategy_map_editor.gd` が `_ready` で `set_editor(func(): return doc._portable_root)`、`_exit_tree` で `set_editor(Callable())`（遊ぶ側の値に戻る）。`scenario_authoring.gd` に setter を付けないのは、検査用の使い捨ての文書（`portable_game.gd`・`game_catalog.gd` など）が値を上書きするため。
  - `sync()`：`set_editor` の関数がある時だけ、その値で `Assets.root` を書き直す（無い時は何もしないので、`Assets.root` を直接替える今の試験はそのまま）。**返る値が空（持ち出しでない作品は `doc._portable_root` が `""`）なら `res://data/strategy` を書く。**呼ぶ所は3つ：`ScriptControl.run` の最初、`cutscene_script_settings_rows.gd` がファイル選択で `Assets.root` を使う前、`cutscene_object_motion_effects.gd` の `apply` が `object_size` を呼ぶ前（`object_size` は `run` より前に `Assets.root` を使う）。
- `Assets.resolve` で同梱の素材も読めるようにする（持ち出し作品にしたことで、今まで読めていた同梱の素材が読めなくならないように）。`cutscene_script_assets.gd` で変えるのはこの2つだけ。
  - 相対の書き方：作品のフォルダに無ければ、同梱の `res://data/strategy` の同じ場所を見る。「無い」は `FileAccess.file_exists` と `ResourceLoader.exists` の両方が偽のこと（書き出したゲームの取り込み済みの画像は `file_exists` だけでは見つからない）。
  - 絶対の書き方：`res://data/strategy` 以下の中なら、作品のフォルダが別でも許す（持ち出し作品は `res://` の参照を書き換えずに保つ。`scenario_assets.gd` の `_is_external_asset`・`_pack_external`）。同梱の外の `res://` は今までどおり断る。
  - どの場合も、拡張子の決まりと「そのフォルダの中」の確かめ（`..` で外へ出られない）は今と同じ。
- この切り替えは `load()` などの段階2の読み込み、`require`、`getaudio` の全部に効く。pixelshader・computeshader はファイルを読まない（中身は文の中、入力はバッファと `"random"` だけ）ので関係しない。

**部品の読み込み**

- `require("名前")` は `<作品のフォルダ>/scripts/名前.lua` を読む。`require("a.b")` は `scripts/a/b.lua`。
- 名前の決まり：`.` で区切った各部分が空でない。`/` `\` `:` と制御文字を含まない。全体 128 字まで。最後に `Assets.resolve(path, ["lua"])` を通し、空なら断る。絶対パス・`res://`・`..` は書けない。
- 読み込みは**文字のソースだけ**（`load(source, "@部品名", "t", env)`。バイトコードは受けない）。部品の env は、呼んだ文と同じ囲い（`obj`・`library`）。部品が作った大域の関数は、その回の文からも見える。
- 戻り値は部品の `return` の値（nil なら true）。1回の文の中では1回だけ動かし、同じ名前は同じ値を返す。次の回（次のコマ）はまた動かす。翻訳した結果は「場所＋中身のハッシュ」で覚える。
- 上限：1ファイル 64 KiB、1回の文で合計 256 KiB・32 個、入れ子 8 段。循環（読み込み中の名前をもう一度）は誤り。命令数の上限は本体と合計で数える。
- 失敗（無い・大きすぎる・書き方の誤り・循環・上限）は Lua の誤りにする（`pcall` で受けられる。受けなければ今の「文の誤り」と同じ扱いで何も変えない）。
- `package`・C の拡張・DLL は作らない。`obj.module(名前)` は nil を返し、物ごとに1回ログ。
- テキストの `<?…?>` の中でも使える（読むだけなので）。
- 持ち出し（`scenario_assets.gd` の `export_folder`）：**写し元は、`source_root` が空でなければ `<source_root>/scripts/`、空（初めての持ち出し）なら `res://data/strategy/scripts/`**。`Assets.root` は使わない。写し先は `<書き出し先>/scripts/`。下のフォルダも含めて `.lua` だけを写す（深さ8まで）。写し元が無ければ何もしない。途中で失敗したら、今の後片づけで `scripts/` の分も消す。書き出し設定（`export_presets.cfg`）は `*.lua` を含むので変えない。

### 3.3 obj.getaudio（6b）

`n, rate[, buf] = obj.getaudio(buf, file, type, size)`。buf が表なら 1 番目から書き込み、nil なら3つ目の戻り値で表を返す。引数がおかしいときは誤りにせず `0, 0` を返す。

- **`rate` は 48000 固定**（ファイル指定も audiobuffer も。`0, 0` を返す時は除く）。元の速さが違うサンプルは直線補間（前後2つの値の間を比例で埋める）で 48000 にそろえてから、pcm・FFT・混ぜる計算に使う。元の速さは、直接読む WAV ならファイルの速さ、`mix_audio` で読むなら装置の出力の速さ（`AudioServer.get_mix_rate()`。`cutscene_waveform.gd` の波形の読みと同じ）。

- `file`：
  - `"audiobuffer"`：今の場面の**音の帯**（kind `audio`、有効なもの。ほかの場面を入れ子にした中の音は入れない）を足したもの（判断5）。動画の音・台詞の声・ゲームの BGM と効果音（`Audio`）は入れない。写す計算は下の「audiobuffer の計算」。
  - それ以外：作品のフォルダの中の `wav`・`ogg`・`mp3` だけ（`Assets.resolve`）。追加の形式（ffmpeg を起動して読むもの）と FLAC などは、スクリプトからは読まない（判断6）。
- 位置：ファイルは物の時刻（`obj.time`）の位置から。audiobuffer は場面の今の時刻から。
- `type`（末尾に `.l`・`.r` で片側。無ければ左右の平均）：
  - `"pcm"`：その位置から `size` 個（上限 4096、省くと 1024）。値は 16bit の大きさ（−32768〜32767）。
  - `"spectrum"`：その位置から 2048 個を FFT（音を周波数ごとの強さに分ける計算。窓はハン窓）し、0〜半分の周波数を `size` 本（上限 1024、省くと 32）に等分して、各本の最大を返す。大きさは「いっぱいの正弦波1本で約 32767」（推測）。
  - `"fourier"`：同じ FFT の 1024 個（`size` は見ない。推測）。
  - ほかの文字：`0, 0`。
- 範囲外の時刻・鳴っている帯が無い：`n = size` で全部 0。`file` で指定したファイルが読めない：`0, 0` とログ1回。
- **下見と書き出しで同じ**：装置の音を録らず、ファイルのサンプルと時刻だけで計算する。止めて時刻を動かしても同じ値になる。動画の書き出しは今の `cutscene_editor.gd` には見当たらないので、作らない（将来足しても同じ計算が使える）。
- **audiobuffer の計算**：今の音は2か所で計算している。両方を同じにする。
  - 帯の値：`cutscene_sample.gd` に画面の物を作らない static 関数 `sounding(shot, at) -> Array`（`{id, source, offset, volume, pan, mono, track}`）を足し、今の帯の値の計算（キー・フェード・音量調整・`layer_audio`・時間制御・`_apply_audio_controls` のグループ制御(音声)と音声バッファの帯）を同じ関数で使う。`Cuts.sample` は呼ばない（スクリプトの中から呼ぶと回り込む）。
  - 混ぜ方：`cutscene_canvas.gd` の `_sync_audio`（4296 行）と同じ式。音量＝`pose.volume` × `audio_mix[区分]`/100（区分は `track.audio_group`。無い・指定が無ければ 100）。**音楽を下げる分も入れる**：`audio_mix.duck_music` が 100 未満、`audio_mix.voice` が 0 より大きく、`sounding` の中に区分 `voice` で音量が 0 より大きい読める帯がある時、区分 `music` の帯に `duck_music`/100 を掛ける。台詞の声はこの判定にも入れない。繰り返し（`audio_loop`）は `_audio_frame_offset` と同じ位置の決め方。
  - 左右：`pose.mono` があれば先に左右を平均し、次に `p = pan / AUDIO_PAN_LIMIT` で `L' = L×c(1−p) + R×(1−c(1+p))`、`R' = R×c(1+p) + L×(1−c(1−p))`（`c` は 0〜1 に収める。Godot の定位の効果と同じ式のつもり。推測）。
  - 掛けないもの：遊ぶ人の音量設定、下見の音量つまみ・消音・単独試聴。足した後は 16bit の範囲に収める。
  - **飛ばす帯**：`m4a`・`flac` などスクリプトから読めない形式の帯と、作品のフォルダの外のファイルの帯（本当の場所は canvas と同じ `Rig.image_path(SOURCE_BASE, source)` で出してから `Assets.resolve(…, ["wav","ogg","mp3"])` を通す）。飛ばした帯は無いものとして残りを足し、ログ1回。
- **場面と時刻の渡し方**：`ScriptControl.run(source, values)` は作品を受け取らないので、引数は変えず、`cutscene_script_audio.gd` に static の `begin(shot, at)`・`finish()` を置く（画素の `Pixels.begin` と同じ形）。`cutscene_script_control.gd` の `apply` が `run` の前後で呼ぶ。`shot` は `context.shot`。`frame_key`（`context.options.frame_key`、「時刻×10000|帯の id」）の数は `track.start + age`（`cutscene_object_motion_effects.gd` の `apply`）だが、`age` は `key_origin(track)`（`key_start`、無ければ `start`。`cutscene_sample.gd`）から数えるので、分割した帯（`key_start < start`）ではそのままだとずれる。そこで **`at` ＝ `frame_key` の「|」の前の数 ÷ 10000 − `track.start` ＋ `key_origin(track)`** とする。`track` は「|」の後ろの id で `shot.tracks` から引く。
  - `shot` か `frame_key` が無い時、id の帯が見つからない時は `begin` せず、audiobuffer は `n = size` で全部 0。テキストの `<?…?>`、文字ごとの効果の呼び出し（`{"index": …}` だけが渡る）などがこれに当たる。
  - 許すずれ：時間制御・クリック待ちの中では、`at` が場面の今の時刻と違うことがある。文字ごとの呼び出しは上のとおり全部 0。どれも直さない。
- デコード：8/16bit の WAV は中身を直接。ほかは `AudioStreamPlayback.mix_audio`（波形表示と同じやり方）。`AudioNative`（C++）と `Audio` は変えない。
- 上限：1回の文で 8 回まで。1ファイル 64 MiB・10 分まで。覚えるのは 8 本・合計 256 MiB まで（古い順に捨てる）。結果は「中身（ファイルなら場所と更新時刻、audiobuffer なら帯の一覧の値）・位置・種類・片側」で覚える。
- **1コマ全体の上限**（FFT を GDScript で計算するので、物が多いと重い）：画面の更新1回（`Engine.get_process_frames()`）の間に、覚えに無く**新しく計算する**のは合計 32 回まで、そのうち FFT は 8 回まで、新しいファイルのデコードは 2 本まで。audiobuffer で混ぜる帯は 32 本まで（超えた帯は飛ばす）。超えた呼び出しは `0, 0` とログ1回。数は仮で、6b で FFT 1回の時間を測って報告する。
- 帯は 32 本まで混ぜるが、違うファイルは覚え（8 本・256 MiB）に入る分だけ。入らないファイルの帯は帯の並び順で飛ばしてログ1回（今のコマで使っている音は捨てないので、読み直しは続かない）。

### 3.4 pixelshader（6c・6d）

#### 書き方（判断1）

```lua
--track@bright:明るさ,-100,100,0
--[[shader@psmain:
uniform float bright;
vec4 psmain(vec4 pos, vec2 uv) {
    vec4 c = texture(src0, uv);
    return vec4(c.rgb + bright, c.a);
}
]]
obj.pixelshader("psmain", "object", "object", {bright / 100})
```

- AviUtl2 の説明書で確かめた範囲では、シェーダーの定義は `--[[pixelshader@名前:` と `--[[computeshader@名前:` の2つで、`--shader` という行は無い。こちらは `--[[shader@名前:` を足す。
- 貼った HLSL の `pixelshader@`・`computeshader@` の区切りは消さずに残せる（動かさない）。同じ名前の `shader@` があればそれを使う。HLSL しか無い名前を呼んだら、「shader@ に書き直してください」と物ごとに1回ログを出し、false を返して文は続ける。
- 区切りの中身：`uniform float|vec2|vec3|vec4 名前;` の行（定数の受け取り）、手伝いの関数、入口の `vec4 名前(vec4 pos, vec2 uv)`。`pos.xy` は出力の画素の位置、`uv` は 0〜1。
- 使える入力：`src0`〜`src3`（resource の順）。大きさは `textureSize(src0, 0)`、出力の大きさは `target_size`。`"random"` を resource に渡すと 256×256 の乱数の絵（r だけ）。
- 色は段階3の `getpixel` と同じ「色に不透明度を掛けていない」値の 0〜1（推測。HLSL から移すと半透明の縁の見え方が違うことがある）。
- 定数：`{…}` の数を、`uniform` を書いた順に詰める（`vec3` は3個使う）。HLSL の 16 バイト区切りの詰め方はまねない。足りない分は 0、余りは捨てる。
- `複数登録` の文では、選んでいる区切りの中の定義だけを使う。`名前@スクリプト名` は使えない（ログ）。

#### 呼び方と描き方

`obj.pixelshader(name, target, resource, constants, blend, sampler)`。成功で true。
- target：`"object"`・`"tempbuffer"`・`"framebuffer"`・`"cache:名前"`（長い名前・短い名前は今の決まり）。まだ無いバッファは false。出力の大きさは target の今の大きさ（`obj.w`・`obj.h` は変わらない）。
- resource：同じ名前の表か文字1つ。4 個まで。target と同じ物は、掛ける前の写しを読む。
- blend：`"copy"`（既定）・`"mask"`（不透明度だけ掛ける）・`"draw"`・`"add"`。
- sampler：`"clamp"`（既定）・`"clip"`・`"loop"`・`"mirror"`・`"dot"`。区切りの中の `texture(src…, uv)` は、組み立てる時にこの決まりを持つ関数へ置き換える。
- Lua は描画リストに `{op = "shader", …}` を足すだけ。描き手がその位置で、効果の回と同じ「読む回を1つ開く」形で描く。組み立てたシェーダーは中身のハッシュで覚える。

#### 段階3・4との組み合わせ（順番は文に書いた順）

- shader を呼ぶ前に、resource と target に書いた画素の差分を先に出す（段階3の `px_flush`）。
- 呼んだ後、target の下地は「GPU にしか無い」になる（`px_reset`）。その後の `getpixel` は段階3の読み戻し（1コマ前の値）になる。
- `obj.effect` → shader → `obj.effect` → `draw` はそのままの順で掛かる。前置きの effect の判定では、shader の命令があれば「途中」になる（描画リストが空でなくなるので今の決まりのまま）。
- 時間で変わる値は定数で渡す。シェーダーの中の `TIME` は使えない（下見と再生で同じ絵にするため）。
- multiobject の中でも使える。テキストの `<?…?>` の中では何もしない。

### 3.5 computeshader（6e。判断2）

AviUtl2 の computeshader は画素を好きな場所へ書けるが、Godot のシェーダー言語では「自分の画素の色を返す」形しか書けない。そこで `obj.computeshader(name, target, resource, constants, countX, countY, countZ, sampler)` は、**同じ名前の `shader@` を、最初の target に pixelshader と同じように掛ける**（blend は copy、count は読み飛ばす、target が複数なら2つ目以降は変えない）。離れた画素へ書く・順に足し込むスクリプトは動かないので、`shader@` が無いときは「compute は1画素ずつの shader@ に書き直してください」とログを出して false。

### 3.6 シェーダーの安全の守り（判断3・4）

配られた作品の shader は、遊ぶ人の GPU で動く。重すぎると画面が固まる・アプリが落ちる。次を**全部**入れる（6d。守り無しで実行だけを先に入れない）。

1. **読める範囲を絞る**：区切りは 16 KiB・1文で 8 個まで。まず注釈（`//`、`/* */`）を空白に置き換える。閉じていない `/*`、置き換えた後に ASCII の文字・タブ・改行以外があれば使わない。**検査も翻訳も、この置き換えた後の文字だけを使う**（元の文字は Godot に渡さない。検査と翻訳の食い違いを作らないため）。その文字に次があれば使わない：`#`（`#include` はゲーム内のファイルを読めるため）、`\`、`shader_type`・`render_mode`・`varying`・`global`・`instance`・`group_uniforms`・`stencil_mode`・`struct`・`[`・`while`・`do`・`switch`・`TIME`・`out`・`inout`、`sampler`・`isampler`・`usampler` で始まる語、`SCREEN_`・`hint_`・`ah_`（こちらの内部用）で始まる名前、決まった形以外の `uniform`。
2. **呼び出しと繰り返しを数えられる形だけにする**：
   - 呼べる関数は、こちらの一覧にある計算の関数・`texture`・`texelFetch`・`textureSize`・自分で定義した手伝いの関数だけ。
   - **自作関数の再帰は全部不可**。入口の関数はどこからも呼べない（自分自身からも）。手伝いの関数は、入口より前に定義し、他の自作関数（自分を含む）を呼ばず、繰り返しを持たない。同じ名前の定義は1つだけ。一覧の関数・`src0`〜`src3`・`target_size` と同じ名前は付けられない。
   - `texture`・`texelFetch`・`textureSize` の第1引数は、`src0`〜`src3` の字そのものだけ（変数・式・手伝いの引数は不可）。
   - 繰り返しは入口の中の `for (int i = 0; i < 数; i++)` か `for (int i = 0; i <= 数; i++)` だけ（`i` は好きな名前。条件は `i < 数`・`i <= 数` の2つの形だけで、`数` は書いた10進の整数）。中で `i` に代入・`++`・`--`・同じ名前の宣言をしない。入れ子の回数の掛け算は 256 まで（`<=` は数＋1回）。
3. **量の上限**：
   - 1画素の `texture`・`texelFetch` の読みは 256 まで（繰り返しの回数を掛け、手伝いの中の読みも呼んだ回数だけ数える）。
   - 1画素の**計算の重み**は 8192 まで。演算子（代入・比較・論理・単項・`++` も）と関数の呼び出し（`vec3(…)` などの型を作る形も）を 1、`texture`・`texelFetch` を 8 と数える。手伝いの呼び出しは「1＋その手伝いの重み」。繰り返しの中は回数を掛ける（入れ子は掛け合わせる）。`if`・`?:` は両側を足す。
   - 出力は縦横 4096 まで。**1コマの合計**は、「出力の画素数 × max(1, 読み回数)」が 268,435,456 まで、かつ「出力の画素数 × max(1, 計算の重み)」が 8,589,934,592 まで（1920×1080 を1回なら重み約 4100 まで）。1回の文で 16 回まで。超えた分は掛けずに素通し（ログ1回）。
4. **翻訳の上限**：新しい shader の翻訳は1コマで 2 個まで（残りは次のコマ）、起動中 64 個まで。翻訳に失敗したら、その中身は二度と試さず素通し。
5. **遊ぶ人が切れる**：`data/system/settings.json` に「作品の特殊な描画（シェーダー）」の入/切を足す（既定は入）。切なら pixelshader・computeshader は false。
6. **固まった後は自動で止める**：初めて使う shader は、使う前に `user://` に「試し中」と記録する（中身のハッシュ）。消すのは次のどちらか。(a) 使い始めてから画面の更新が 60 回過ぎた（**その shader を描くのをやめても数える**。`SceneTree.process_frame` で数える）。(b) アプリが普通に終わる（`bridge.gd` の `_exit_tree` から呼ぶ）。次の起動で「試し中」が残っていれば（固まった・落ちた）、その中身は止める一覧へ移す。短い帯の下見や、すぐ閉じただけでは止まらない。設定を切→入にすると一覧を空にする（`Bridge.set_setting` には通知が無いので、`bridge.gd` の `set_setting` がこの項目の切→入を見て呼ぶ）。

それでも、古い PC では上限内でも重いことはある（上限の数は仮。6d の試験で実測して報告する）。

### 3.7 場面切替のスクリプト（6f。判断8）

- 新しい項目「**スクリプト(シーンチェンジ)**」を足す（場面切替の帯 `transition_object`。項目は `"スクリプト"` の文字1つ）。追加の一覧のシーンチェンジの仲間に並ぶ。`obj.effect` からは呼べない。
- 文の中：`obj`＝切り替える前の場面の絵（画面の大きさ、`x`・`y` は 0）。`framebuffer`＝後の場面の絵。`obj.getvalue("scenechange")`＝進み具合 0〜1（帯の時刻 ÷ 長さ）。`obj.time`・`obj.totaltime` は帯のもの。
- 出来上がりは「後の場面を下地にして、その上にスクリプトの描いたもの」。何も描かず obj も変えなければ、前の場面がそのまま出る（推測）。`copybuffer("tmp","frm")`・`load("framebuffer")` は後の場面を読む。
- 頭書きの欄（段階5）はこの帯でも出す。値は帯の `script_values`。
- 普通の物のスクリプトでは `scenechange` は今どおり 0。
- 文の誤りのときは、切り替えずに後の場面を出してログ。

### 3.8 カメラ制御のスクリプト（6g。判断9）

- カメラ制御の帯に「スクリプト制御」を付けられるようにする（カメラ効果と同じ並び。上から順に掛かる）。
- 文の中で `cam = obj.getoption("camera_param")` は、**その時点の本当のカメラの値**を返す。`obj.setoption("camera_param", cam)` で書き戻すと、カメラが動く。`obj.time`・`totaltime` はカメラの帯のもの。物の絵は無い（`obj.w`・`obj.h` は 0、draw・load・effect・画素・shader は何もしない）。
- 呼び方：今の `CameraControl.state(pose, target, track, age)` は場面のフレームレート・画面の大きさを受け取らない。5つ目の引数 `scene := {}`（`{"shot": 作品, "layer": 段の番号, "length": 帯の長さ}`）を足し、呼び手の `cutscene_sample.gd`（`_active_cameras`、2144 行）が `shot`・`camera.layer`・`_key_horizon(camera.track)` を渡す。`state` はこれと `age`・帯の開始で `values_of` の context を作る（空なら今の既定の 60・1920×1080。`cutscene_mmd_place.gd` の呼び方は変えない）。`cutscene_script_control.gd` は要る時に `load()` する。
- 対応：`x,y,z`＝カメラの座標、`tx,ty,tz`＝目標点、`rz`＝傾き（今の「傾き」と同じ向き。正の値で絵は左回り＝反時計回りに回る。AviUtl2 と同じかは推測）、`ux,uy,uz`＝上の向き（既定 0,1,0。こちらの内部へは y の符号を反対にする）、`d`＝焦点距離。`rx`・`ry` は使わない（ログ1回）。数でない・無限の値はその項目だけ無視。
- 文の誤り・命令数の上限では、カメラは変えない。
- 普通の物のスクリプトの `getoption("camera_param")` は今のまま（固定の値）。

### 3.9 保存の形

版は上げない（完成前は足すだけ）。

```json
{"kind": "transition_object", "filter_name": "スクリプト(シーンチェンジ)",
 "filter_options": {"スクリプト": "a = 1 - obj.getvalue('scenechange')\nobj.draw(0,0,0,1,a)"},
 "properties": {}, "script_values": {"track0": 30.0}}
```

- require・getaudio・shader は、新しい保存の鍵が無い（文とファイルの中）。
- カメラ制御は、今ある `attached_effects` の「スクリプト制御」の項目そのまま。
- 古い版のアプリは「スクリプト(シーンチェンジ)」を知らないので、その帯のある作品を正しく読めないことがある（完成前なので受け入れる）。

---

## 4. 小段の一覧

順番：6a → 6b → 6c → 6d → 6e → 6f → 6g（全部順に。6f・6g は 6b〜6e に依存しないので、順番の入れ替えはできる）。作業ブランチは `claude/2673-stage6<記号>`。起点は前の小段が入った本線。
どの小段も、段階1〜5の既存の試験（`cutscene_script_control_*.gd`・`cutscene_script_s2_*`〜`s5_*`・`cutscene_object_motion_effects.gd`）が**変えずに**合格することを条件に含む。画素の試験は、段階2・3の描き手の試験と同じ起動方法で動かす。
担当の目安：6a〜6b・6e〜6g は implementer、6c・6d（安全の中心）は implementer が作り、reviewer が「守りを抜ける文」を必ず試す。

### 6a require
- 触るファイル：`cutscene_script_require.gd`・`cutscene_script_root.gd`（新規）、`cutscene_script_control.gd`、`cutscene_script_assets.gd`（3.2 の同梱を見る分だけ）、`bridge.gd`（`core` の setter だけ）、`strategy_map_editor.gd`（`set_editor` の2行だけ）、`cutscene_script_settings_rows.gd`（`sync()` を呼ぶだけ）、`cutscene_object_motion_effects.gd`（`object_size` の前で `sync()` を呼ぶだけ）、`scenario_assets.gd`（`scripts/` を写す分だけ）、`tests/cutscene_script_s6_require.gd`。
- 合格の試験：
  1. `scripts/util.lua` の関数を呼べる。`require("a.b")`。同じ回の2回目は同じ表。
  2. `..`・絶対パス・`res://`・`user://`・`/`・`\`・`:` の名前はすべて失敗。作品のフォルダの外のファイルは読めない。
  3. バイトコードは読まない。部品の中でも `os`・`io`・`load`・`package` は nil。
  4. 循環、9 段、33 個、64 KiB 超、書き方の誤り、無いファイルが誤りになり、`pcall` で受けられる。部品の中の無限ループは命令数の上限で止まる。
  5. ファイルを書き換えると次の回から新しい中身。`obj.module` は nil で文は続く。
  6. 作品のフォルダの切り替え：持ち出し作品の `portable_work` を持つ `Bridge.core` を入れると `Assets.root` がそのフォルダ、null で `res://data/strategy`。制作画面の `_portable_root` が `run` の時に反映され、空（持ち出しでない作品）なら `res://data/strategy` になり、閉じると戻る。持ち出し作品でも、同梱の素材の相対指定と `res://data/strategy/…` の絶対指定が読め、同梱の外の `res://` は断る。`run` より前の `obj.w`・`obj.h` も今の作品の画像の大きさになる。`Assets.root` を直接替える今の試験が変わらず通る。
  7. 持ち出し（`source_root` が空の時と、ある時の両方）の先に `scripts/` の `.lua` があり、その作品を開くと `require` できる。

### 6b getaudio
- 触るファイル：`cutscene_script_audio.gd`（新規）、`cutscene_script_control.gd`、`cutscene_sample.gd`（`sounding` と、そのための帯の値の計算の切り出し）、`tests/cutscene_script_s6_audio.gd`（試験の音は試験コードの中で作る。音のファイルを入れない）。
- 合格の試験：
  1. 作った正弦波の WAV で、pcm の値・`.l`／`.r` が合う。元が 44100 の WAV でも `rate` は 48000 で、周波数がずれない。
  2. spectrum の一番強い本が正しい周波数。fourier は 1024 個。
  3. audiobuffer：帯が無ければ 0、帯の音量・フェード・`audio_mix`（区分と、音楽を下げる分）・左右が反映される、場面の時刻が同じなら何度呼んでも同じ値、遊ぶ人の音量設定を変えても同じ値。`shot` か `frame_key` が無ければ全部 0。
  4. `file` がフォルダの外・`flac`・追加の形式なら `0, 0`。audiobuffer ではそういう帯を飛ばして残りを足す。変な引数で文が止まらない。9 回目は `0, 0`。1コマ全体の上限を超えた呼び出しは `0, 0`、次のコマはまた計算する。
  5. 今までの音の再生の試験が変わらず通る。
  6. 分割した帯（`key_start < start`）の文で audiobuffer を読むと、分割前の帯が同じ場面の時刻で読んだ値と同じになる。

### 6c shader の読み手と安全の検査（画面なし）
- 触るファイル：`cutscene_script_shader.gd`（新規）、`tests/cutscene_script_s6_shader_check.gd`。
- 作ること：区切りを取り出す、3.6 の 1・2 の検査、Godot のシェーダーの文字を組み立てる（実行はしない）。
- 合格の試験：
  1. 見本の文から定義と `uniform` が読める。HLSL の区切りは「HLSL だけ」と分かる。
  2. 3.6 の禁止のそれぞれ（注釈や改行で分けて隠した形を含む）が断られる。
  3. `while`、数字でない上限、`i < 数`・`i <= 数` 以外の条件、i の書き換え、掛け算 257、手伝い関数の中の繰り返し・呼び出し、読み 257 が断られる。
  4. 抜け道：入口の自己呼び出し・入口を手伝いから呼ぶ、`out`・`inout`・`sampler2D` の引数、`texture`・`texelFetch` の第1引数が `src0`〜`src3` の字でない形、注釈で分けた形（`te/**/xture` など）、ASCII でない文字、閉じていない `/*`、がすべて断られる。
  5. 計算の重み：256 回の繰り返しに `sin`・`pow` を大量に書いた形、重い手伝いを何百回も呼ぶ形が上限で断られる。普通のぼかし（64 回の読み）は通る。
  6. 定数の詰め方。組み立てた文字に利用者の `shader_type` などが混ざらない。日本語の注釈がある区切りは通り、組み立てた文字には残らない。

### 6d pixelshader の実行と守り
- 触るファイル：`cutscene_script_control.gd`、`cutscene_script_render.gd`、`cutscene_script_shader.gd`、`shaders/cutscene_script_user*`、`data/system/settings.json`、`bridge.gd`（`set_setting` の切→入と、`_exit_tree` の呼び出しだけ）、`tests/cutscene_script_s6_shader_render.gd`・`cutscene_script_s6_shader_guard.gd`。
- 試験0：翻訳に失敗したことを GDScript から分かる方法を確かめる（例：目印の `uniform` が一覧に出るか）。分からなければ止めて architect に戻す。
- 合格の試験：
  1. 色を反転する・2枚を混ぜる・定数を使う、の画素が合う。blend 4種・sampler 5種。
  2. effect → shader → draw、shader → getpixel（次のコマで値が読める）、putpixel → shader の順番。
  3. HLSL だけ・翻訳の失敗・上限超え・設定が切：false か素通しで、文の残りは動く。
  4. 「試し中」の記録を置いて起動し直した形で、その shader が止まる。設定の切→入で戻る。60 回の更新の前に描くのをやめた場合と、60 回の前に普通に終了した場合は、記録が残らず次も動く。
  5. 1コマの合計（読み・計算の重み）を超えた分が素通しになる。
  6. 上限いっぱいの shader を 1920×1080 に掛けた時の1コマの時間を報告に書く（両方の描画方式のうち、試せた方）。

### 6e computeshader
- 触るファイル：`cutscene_script_control.gd`、`tests/cutscene_script_s6_compute.gd`。
- 合格の試験：3.5 の形（同じ名前の `shader@` が最初の target に掛かる、count を読み飛ばす、HLSL だけは false とログ、守りが pixelshader と同じに効く）。

### 6f 場面切替のスクリプト
- 触るファイル：`cutscene_filter_fields.gd`・`cutscene_object_catalog.json`・`cutscene_blank_menu.json`（項目を1つ足すだけ）、`cutscene_sample.gd`、`cutscene_canvas.gd`（要るときだけ）、`cutscene_object_filter_chain.gd`、`cutscene_script_control.gd`、`cutscene_script_render.gd`、`cutscene_script_effects.gd`（呼べない効果の一覧に足すだけ）、`cutscene_filter_options.gd`・`cutscene_script_settings_rows.gd`（欄を出すだけ）、`tests/cutscene_script_s6_scene.gd`。
- 試験0：効果の名前の数や一覧を固定で確かめている既存の試験を探す。項目を足すと落ちる試験があれば、直さずに architect へ報告する。
- 合格の試験：
  1. 保存→読み込みで帯が残る。追加の一覧に出る。今ある 11 個の切り替えの見え方は変わらない。
  2. クロスフェードの文で、始め＝前、真ん中＝半分ずつ、終わり＝後の画素。
  3. 何もしない文は前の場面。誤りの文は後の場面とログ。
  4. `load("framebuffer")`・`copybuffer("tmp","frm")` が後の場面。`scenechange` が 0→1。
  5. 頭書きのつまみが欄に出て、値が効き、保存される。

### 6g カメラ制御のスクリプト
- 触るファイル：`cutscene_camera_control.gd`、`cutscene_sample.gd`（`_active_cameras` が `state` に場面の情報を渡すだけ。3.8）、`cutscene_script_control.gd`（`apply_camera` を足し、結果に `camera_param` を返す）、`cutscene_effect_menu.gd`（カメラ制御の帯の一覧に足す）、`cutscene_script_settings_rows.gd`（要るときだけ）、`tests/cutscene_script_s6_camera.gd`。
- 合格の試験：
  1. 書き戻さない文は、カメラの行列が付ける前と同じ。
  2. `tx` を足すと目標点が動く。`rz` を 90 足すと、画面の中央より右にある物が中央の真上に来る（反時計回り）。`d` で焦点距離。文の中の `obj.framerate`・`screen_w`・`screen_h` は場面の設定。
  3. 手ぶれと並べた時、上から順に掛かる。誤りの文は無視。無限の値は無視。
  4. カメラ制御の帯に追加でき、保存→読み込みで残る。付けていない作品は今と同じ。

---

## 5. 危険への守り（まとめ）

| 危険 | 守り |
|---|---|
| 作品の文が遊ぶ人の PC のファイルを読む・書く | Lua は囲いの中（`os`・`io`・`load`・`package` は見えない）。ファイルは全部 `Assets.resolve` を通し、作品のフォルダ（と同梱の `res://data/strategy`）の中の決まった種類だけ。書く関数は作らない |
| 作品が外のプログラムを動かす | getaudio は ffmpeg を使う形式を読まない。DLL・C の拡張は作らない |
| シェーダーからゲーム内のファイルを読む | `#` を全部断る |
| 重いシェーダーで固まる・落ちる | 3.6（再帰の禁止、繰り返し・読み回数・計算の重み・画素数・翻訳数の上限、切る設定、固まった後の自動停止） |
| 重い音の計算で固まる | 文ごと・1コマ全体の回数、長さ、記憶の上限（3.3） |
| 部品の無限ループ・巨大な読み込み | 命令数の上限（本体と合計）、大きさ・個数・深さの上限、Lua の記憶の上限（今の 8 MiB） |

残る弱点：`Assets.resolve` はファイルの別名（シンボリックリンク）の先をたどらない（段階2からの既知の限界）。

---

## 6. 段階6でやらないこと

移動方法のスクリプト（.tra2）、`obj.module` の中身、`obj.data`、`--filter`、`名前@スクリプト名` のシェーダー、HLSL の自動変換、C++（`native/`）の変更、動画の書き出し。

## 7. 完了の扱い

各小段は、独立レビューと試験の結果を #228 に記録してから次へ進む。6g の後、#2673 の一覧（1章の表）を実装に合わせて更新し、「やらない」と決めた物は理由と一緒に Issue に残す。

---

## 8. 作者に決めてほしいこと

**決定（作者 2026-12-22）：10点ともおすすめの A（図 ui/aviutl-stage6-shader-audio-decisions.png）。**

それぞれ A がおすすめ。

1. **貼ったシェーダーをどう扱う？**（シェーダー＝画素の色をグラフィックボードで計算する小さなプログラム。AviUtl2 の書き方はそのままでは動かない）
   - A：`shader@` という新しい区切りに、Godot の書き方で書き直してもらう。元の HLSL は残しても邪魔にならない。
   - B：`pixelshader@` の名前のまま、中身を Godot の書き方に置き換えてもらう。
   - C：HLSL を自動で翻訳する仕組みを作る。
   - 理由：A はどちらの書き方かが一目で分かり、間違いが起きにくい。C は作る量が大きく、うまく翻訳できない文が多く残る。
2. **computeshader（画素を好きな場所へ書ける強いシェーダー）は？**
   - A：「1画素ずつ色を決める」形に書き直せば動くようにする。
   - B：使えないことにして、ログで知らせる。
   - C：Godot の別の仕組み（GLSL の compute）で本格的に作る。
   - 理由：A は少ない手間で画像加工の多くが書ける。C は固まる危険が大きく、古い PC 向けの描画方式では動かない。
3. **シェーダーの守りはどこまで厳しくする？**
   - A：繰り返し・読み回数・計算の量に上限を付け、固まったら次の起動で自動で止める。
   - B：上限はゆるくし、切る設定だけ付ける。
   - C：制限しない。
   - 理由：配った作品で遊ぶ人の画面が固まるのが一番困る。A は一部の凝った文が断られるが、数は後で緩められる。
4. **遊ぶ人の側で、作品のシェーダーは最初から動かす？**
   - A：動かす。設定でいつでも切れる。
   - B：作品ごとに、初めて開く時に「動かしてよいか」を聞く。
   - C：最初は切っておく。
   - 理由：守り（3番）があれば、毎回聞くと遊びの邪魔になる。
5. **getaudio の「編集中の音（audiobuffer）」に何を入れる？**（音の波を見て絵を動かす機能）
   - A：タイムラインの音の帯だけ（帯の音量・フェードは反映）。
   - B：動画の音と台詞の声も入れる。
   - C：audiobuffer は使えず、ファイル名の指定だけにする。
   - 理由：曲に合わせて動かす使い方は A で足りる。B は後から足せる。
6. **getaudio で読めるファイルは？**
   - A：作品のフォルダの中の wav・ogg・mp3 だけ。
   - B：m4a などの追加の形式も読む（裏で別のプログラムを起動する）。
   - C：ファイルは読めず、audiobuffer だけ。
   - 理由：配られた作品の文が、別のプログラムを動かせる道は作らない方が安全。
7. **require（別ファイルの部品を読む）の置き場所は？**
   - A：作品のフォルダの `scripts/` の中だけ（無ければ、ゲームに同梱の `scripts/` も見る）。
   - B：作品のフォルダの中ならどこでも。
   - C：require は作らない。
   - 理由：置き場が1つなら、配る時の写し忘れと、意図しないファイルの読み込みが起きにくい。
8. **自作の場面切替はどう足す？**
   - A：追加の一覧に「スクリプト(シーンチェンジ)」を足す。
   - B：今の「シーンチェンジ」の「種類」の中に「スクリプト」を足す。
   - C：作らない。
   - 理由：A は今ある切り替えに手を入れないので、壊れにくい。
9. **自作のカメラの動き（カメラ制御のスクリプト）はどう付ける？**
   - A：カメラ制御の帯に、今の「スクリプト制御」を付けられるようにする。
   - B：カメラ専用の新しい効果を足す。
   - C：作らない。
   - 理由：覚える名前が増えず、手ぶれなどと同じ場所に並ぶ。
10. **残りの種類（動き方のスクリプト .tra2 と、DLL の部品 obj.module）は？**
    - A：この段階ではやらない。.tra2 は欲しくなったら別の Issue、DLL は作らない。
    - B：.tra2 もこの段階に入れる。
    - C：両方とも「作らない」と今決める。
    - 理由：.tra2 はキーの補間（点と点の間の動き方）の仕組みに手を入れる別の大きさの作業。DLL は安全の点で入れない。
