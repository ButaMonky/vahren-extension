# #2673 段階7c：効果「マウスに合わせて動く」（台本を書かない人向け）

親 Issue：#2673。[段階7の仕様書](ISSUE-2673-stage7-mouse-input.md) の決定10 A（次の小段で効果を足す）と順番2の実施。
AviUtl2 には無い、こちら独自の効果。rikky_module の説明書・コードは写さない・移植しない。

**状態：9章の6点はすべて A に作者決定（2026-12-23）。この下の本文はその形。独立点検の指摘も反映済み。**

担当・作業ブランチ・PR・競合確認は、渡す前に #228 に記録する。

```scope
allow: docs/codex/tasks/ISSUE-2673-stage7c-mouse-follow.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_fields.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_options.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_motion_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_input.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_mouse.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.json
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.json
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_catalog.json
allow: prototypes/09_strategy/tests/cutscene_script_s7_follow_*.gd
allow: prototypes/09_strategy/tests/cutscene_script_s7_follow_*.gd.uid
allow: prototypes/09_strategy/tests/editor_issue_1645_effect_bands.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_object_catalog.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/scripts/gimmick_view.gd
deny: prototypes/09_strategy/scripts/bridge.gd
deny: prototypes/09_strategy/project.godot
deny: prototypes/09_strategy/tests/cutscene_script_s2_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s3_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s4_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s5_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s6_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s7_input_*.gd
```

---

## 1. できるようになること

物に効果「マウスに合わせて動く」を付けるだけで、再生中や「マウスを試す」で、物がマウスに合わせて動く。文（スクリプト）は書かない。

使い道の例：

| したいこと | 設定 |
|---|---|
| 光の玉がマウスに付いて来る | 動き方「寄る」、追う割合 100 |
| 背景と人物が少しずつ違って揺れる（奥行き） | 動き方「ずれる」、背景は -2、手前の絵は 5 |
| 目がマウスの方を少し見る | 動き方「ずれる」、追う割合 3、横の上限 6、縦の上限 4 |
| スライドのつまみ | 横に動く だけ、横の上限 300、追う時「左ボタンを押している間」 |

## 2. 欄（設定するもの）

| 欄の名前 | 保存の鍵 | 値の範囲（刻み） | 初期値 | 意味 |
|---|---|---|---|---|
| 動き方 | `filter_options["動き方"]` | 「マウスの場所へ寄る」「元の場所からずれる」 | マウスの場所へ寄る | 下の 3 章の式 |
| 追う割合(%) | `own_follow_01` | -200〜200（1） | 100 | 100 でマウスの分だけ全部。負の値は反対向き |
| 遅れ(秒) | `own_follow_02` | 0〜5（0.01） | 0.2 | 0 はぴったり。大きいほどゆっくり追い付く |
| 横の上限 | `own_follow_03` | 0〜4000（1） | 0 | 元の場所から横に離れてよい画素。0 は上限なし |
| 縦の上限 | `own_follow_04` | 0〜4000（1） | 0 | 同じく縦 |
| 横に動く | `filter_options["横に動く"]` | 入・切 | 入 | 切なら横は元のまま |
| 縦に動く | `filter_options["縦に動く"]` | 入・切 | 入 | 同じく縦 |
| 追う時 | `filter_options["追う時"]` | 「いつも」「左ボタンを押している間」「右ボタンを押している間」 | いつも | 離すと元の場所へ戻る（遅れの速さで） |

- 数の欄の定義は `cutscene_filter_fields.gd` の `NUMBERS`・`OPTIONS`・`ROWS`、選択の欄の候補は `cutscene_filter_options.gd` の `CHOICES`（鍵は `"マウスに合わせて動く/動き方"` と `"…/追う時"`）と、`cutscene_script_effects.gd` の `CHOICES` の**両方**に同じ2件を足す（`s4_names` が完全一致を確かめるため）。欄の画面は今の仕組みで自動で出る。
- 中間点やキーで数を変える機能は、ほかの付加効果と同じ（新しいものは作らない）。

## 3. 動きの決め方

用語：**元の場所**＝帯の X・Y（移動や中間点の後、どの効果も掛ける前の値）。**ずらし**＝この効果が物の位置に足す量。

- マウスの舞台の点 = (960, 540) + (写しの x, y)。
- 目標のずらし：
  - 寄る：`(マウスの舞台の点 - 元の場所) × 割合 / 100`。100 で物の位置がマウスに重なる。
  - ずれる：`(写しの x, y) × 割合 / 100`。マウスが画面の中心なら 0。
  - 次に、上限があれば ±上限 に収め、切の軸は 0 にする。
  - 「追う時」のボタンが押されていなければ、目標は 0。
- ずらしは、今の位置に**足す**。前や後の効果（座標・振動など）はそのまま重なる。この効果を2つ付けたら、2つ分足す。
- 遅れ：今のずらし += (目標 - 今のずらし) × (1 - 0.05 ^ (経った秒 / 遅れ))。遅れの秒数でおおよそ追い付く（残り 5%）。遅れ 0 は目標そのもの。
  - 「経った秒」は写しの `clock`（実際の時間）の差（`maxf(0, …)`）。物の時刻では数えないので、クリック待ちで演出が止まっていても動く。
  - 前回追い付いていた（`moving` が false）時は、経った秒を 1/60 にする（一時停止の後などに瞬間移動しないように）。目標との差が 0.5 画素より小さくなったら、目標に合わせて追い付いたことにする。
  - 同じ `clock` で何度採時しても、値は変わらない。
  - ある採時（`seek`）で使われなかった覚えは、その `seek` の終わりに捨てる。
  - 出始め（覚えが無い時）は、ずらし 0 から追い始める。
- 「元の場所」は X・Y の点。背景（X・Y が左上）と会話の窓は、**絵の真ん中**を元の場所にする。真ん中は拡大率込みで決める。背景は「左上 + 舞台の大きさ × 拡大率（効果の前の値） / 2」。会話の窓は「左上 + 幅・高さ / 2」（標準描画の拡大率は窓の真ん中を支点に掛かるので、真ん中は動かない）。
- `画像合成(オブジェクト)` の X・Y は画面の中央が 0。この種類だけ、元の場所に (960, 540) を足して舞台の点にする。
- 例外：この効果の**後**に「座標の拡大縮小(個別オブジェクト)」「座標の回転(個別オブジェクト)」があると、効果でずらした量の一部として、この効果のずらしも拡大・回転される。

### 3.1 マウスが無い時（決まった値）

次の時は、この効果は**何もしない**（ずらし 0、覚えも消す。ゆっくり戻る動きはしない）。

- 写しを入れていない描画（書き出し、「シーン再生」の窓、小さい絵、戦闘中の演出、診断、編集の枠の計算）
- 「マウスを試す」が切の下見
- ゲームや下見で、まだ一度もマウスが動いていない（写しの `seen` が false）

マウスが余白や窓の外へ出た時は、位置はそのまま使う（窓の外では最後の位置。段階7の決定4と同じ）。「中にいるか（inside）」はこの効果では見ない。

## 4. 付けられる帯と、追加の一覧

- 付けられる：動きの付加効果（座標・振動など）が効く物すべて（背景・立ち絵・コマ送りの絵・図形などの物・テキスト・会話の窓・場面の入れ子・画像合成）。レイヤーの効果帯（「フィルタ効果を追加」）からも使え、直前の物に掛かる。
  - テキストの「文字毎に個別オブジェクト」でも、**文章全体**が動く（1文字ずつには掛けない）。
  - 粒子は、付けても効かない（粒子の描画は物の X・Y の値を読まない。今の振動と同じ扱い）。
- グループ制御は、一覧には出るが効かない（振動と同じ）。
- 付けられない：音声の帯、カメラ制御の帯、シーンチェンジ、空きに置くフィルタオブジェクト（`EFFECT_ONLY` に足す）。`obj.effect()` からも呼べない（`cutscene_script_effects.gd` の `NONE` に足す）。
- 追加の一覧：分類「アニメーション効果」の**一番下**（粒子化の次）に「マウスに合わせて動く」。物の帯の右クリック・設定欄の＋（`cutscene_band_menu.json`）と、空きの「フィルタ効果を追加」（`cutscene_blank_menu.json`）の両方。表示設定の一覧（`cutscene_object_catalog.json`）は末尾に足す。
- カメラで画面を動かしている時や、グループ制御の下の物では、「寄る」でもマウスと少しずれる（カメラやグループの分。段階7のスクリプトと同じ）。
- 物自体が移動している時に遅れを付けると、「寄る」では物の移動分も少し遅れて反映される。

## 5. 作り方（型と部品）

### 5.1 `cutscene_script_input.gd`

写しに2つの鍵を**足す**（今の鍵は変えない）。

```json
{"x": 200.0, "y": -100.0, "inside": true, "seen": true, "clock": 12.5, "buttons": {"…": "今と同じ"}}
```

```gdscript
static func neutral() -> Dictionary          # seen=false, clock=0.0 を足す
# store は遅れの覚え。null なら覚えを持たず、遅れ 0 と同じに動く。scope は入れ子の場面の道順。
static func use(snapshot: Dictionary, store: Variant = null, scope := "") -> void
# 目標へ追い付く途中の値を返す。key は帯と効果の番号。store の形は
# {鍵: {"offset": Vector2, "clock": float, "moving": bool, "used": bool}}（鍵の頭に scope が付く）
static func follow(key: String, target: Vector2, delay: float) -> Vector2
static func forget(key: String) -> void

class Collector:
	func tick(delta: float) -> void          # clock を進める
	# move() を一度でも受けたら seen=true。reset() では消さない。
```

### 5.2 `cutscene_object_motion_effects.gd`

- `TITLES` に「マウスに合わせて動く」を足す（`GLYPH_TITLES` には足さない）。
- `_one` に分岐を足し、`ScriptInput.current()` から 3 章の式で `_shift` する。
- 元の場所は、`apply` の `origin`（効果で動かす前の位置）を使う。背景と会話の窓は絵の半分を足した点。`context` で渡す。
- 遅れの鍵は `scope` と次のもの。付けた効果は、帯の `split_group`（無ければ `id`）と、付けた分の中で何個目か。効果帯は `item.seed`（帯の `split_group`、無ければ `id` から作った値）。入れ子の中と外で同じ id でも混ざらないこと。

### 5.3 描画面と画面

- `cutscene_canvas.gd`：`var follow_store := {}`。`_sample_frame` の `ScriptInput.use` に `follow_store` と入れ子の道順（`path`）を渡し、後で今までどおり外す。`present()` と時刻 0 への巻き戻しで `follow_store.clear()`。`func follow_moving() -> bool`（追い付き途中の覚えがあるか。差 0.5 画素以上）。`seek` の始めに覚えの `used` を外し、終わりに使わなかった鍵を捨てる。残像の子の採時は音の道順（`path`）が空なので、覚えの道順は別の引数で子の道順（子画面と同じもの）を渡し、覚えは写し（duplicate）を使って本物を進めない。
- `scenario_event_view.gd`：`_process` で `take()` の前に `_mouse.tick(delta)`。
- `cutscene_preview_mouse.gd`：「マウスを試す」の切替で覚えを消す。`_process` で `tick(delta)`。描き直すのは「`clock` 以外の値が変わった」か「`follow_moving()`」の時（今は写しの全体を比べているので、`clock` を外して比べる。`input_snapshot` 自体は毎回入れ替える）。

### 5.4 保存

新しい効果の名前と欄が増えるだけ。作品・場面・中断セーブの今の形は変えない。ずらしの覚えは保存しない。この効果を使った作品は、この版より古いゲームでは開けない（段階6f と同じ）。

## 6. 小段

| 小段 | 中身 | 作業ブランチ | 依存 | 担当 |
|---|---|---|---|---|
| 7c | この仕様の全部（1 つの PR） | `claude/2673-stage7c-mouse-follow` | 7a・7b（どちらも取り込み済み） | implementer → test-runner → reviewer |

開いている PR との重なり（渡す前にもう一度確かめる）：

| ファイル | 重なる PR |
|---|---|
| `cutscene_object_motion_effects.gd` | #2751 |
| `cutscene_canvas.gd` | #1477 |

## 7. 合格試験

Godot 4.7.2、Linux xvfb、opengl3。結果は成功と失敗の数で報告し、SCRIPT ERROR・leaked が無いこと。画素は段階7の試験と同じ動かし方。物は舞台の中央 (960, 540) の 40×40 の赤い四角、写しは x=200, y=-100, seen=true、特に書かなければ遅れ 0。

### 値と画素 `cutscene_script_s7_follow_values.gd`

1. 寄る 100% → 赤の中心が (1160, 440)。(960, 540) は赤でない。
2. 割合 50% → (1060, 490)。-100% → (760, 640)。
3. 物を (1260, 540) に置くと、寄る 100% → (1160, 440)、ずれる 10% → (1280, 530)。
4. 横の上限 50 → (1010, 440)。縦の上限 50 → (1160, 490)。
5. 「横に動く」切 → (960, 440)。「縦に動く」切 → (1160, 540)。
6. 追う時「左」：押していない → (960, 540)、押している → (1160, 440)。「右」も同じ。
7. 写しなし、`seen`=false → (960, 540)。
8. 遅れ 1.0：`clock`=10 で (960, 540)、11 で (1150, 445)（±2）、同じ 11 でもう一度採時しても同じ、30 で (1160, 440)。
9. 遅れの後に `present()` し直すと、(960, 540) から始まる。写しを空にすると、すぐ (960, 540)。
10. 「座標」X+100 を、この効果の前に付けても後に付けても (1260, 440)。
11. 背景では、絵の真ん中がマウスに重なる（値で確かめる）。
12. 効果帯（直前の物に掛かる）と、入れ子の場面の中の物でも動く。入れ子の中と外で同じ id の帯に遅れを付けても混ざらない。
13. 「文字毎に個別オブジェクト」のテキストは、文章全体が一度だけ動く（2重に足されない）。
14. 音声・カメラ制御の帯、空きのフィルタオブジェクトには出ない。`obj.effect("マウスに合わせて動く")` は何もしない（誤りにならない）。
15. 追加の一覧の 2 か所とも「アニメーション効果」の一番下にあり、表示設定の一覧にもある。右の欄に 8 つの欄が出て、変更と取り消しができる。保存して読み直すと同じ値。値域の外は読み込みで断る。

16. 追い付いた後に数秒置いてからマウスを動かすと、次の採時は 1/60 秒ぶんだけ進む。
17. `画像合成(オブジェクト)`（X・Y は中央が 0）でも、寄る 100% で絵がマウスに重なる。
18. その採時で使わなかった覚えは消える。場面の入れ子の残像があっても、本体の覚えは残像の位置に引きずられない。

### 画面 `cutscene_script_s7_follow_play.gd`

1. ゲームの演出画面：クリック待ちで止まったままマウスを動かすと、次のコマで物が追う。遅れ 0.5 では、数コマかけて近づき、時間の帯は進まない。
2. 「話を進める」で場面が変わると、次の場面は元の場所から追い直す。
3. 下見の「マウスを試す」：一時停止中でも、遅れ付きで目標まで動き、追い付いたら描き直しが止まる。切にすると中央に戻る。
4. 書き出し用の描画（`cutscene_frame_render.gd` の `render`）は中央。

### 既存の試験

- 期待を足すだけ：`editor_issue_1645_effect_bands.gd`（アニメーション効果に1件。値は 100、総数 99 → 100）、`editor_issue_1645_object_catalog.gd`（自前の項目 `OWN` に1件）。実機との照合は弱めない。
- 全部通る：`cutscene_script_s4_names.gd`、段階7の 3 本、`cutscene_script_s2_*`〜`s6_*`、`editor_issue_1645_filter_objects.gd`、`editor_issue_1645_attached_effects.gd`、`cutscene_object_motion_effects.gd`、`check_cutscene_choice_play.gd`。変更前から落ちる件は、変更前の数と並べて書く。

## 8. 危ない所（独立レビューで見る）

- 同じコマで何度も採時する所（残像、モーションブラー、入れ子、下の絵の読み戻し）で、遅れが二重に進まないこと。
- `ScriptInput.use` の覚えを外し忘れて、書き出しや別の描画面に漏れないこと。
- 一時停止中の下見が、追い付いた後も毎コマ描き直し続けないこと。

## 9. 作者の決定（6点。すべて A、2026-12-23）

| # | 質問 | A（おすすめ） | ほかの案 | A を勧める理由 |
|---|---|---|---|---|
| 1 | 動き方はどれを用意する？ | 「マウスの場所へ寄る」と「元の場所からずれる」の2つから選ぶ | B：寄るだけ／C：ずれるだけ | 付いて来る物と、背景の奥行きの揺れは式が違う。欄1つで両方作れる |
| 2 | どこまで調整できる？ | 割合・横と縦の上限・横と縦の切替 | B：割合だけ／C：A に加えて、マウスの方を向く・大きさも変える | B は画面の端まで飛び出すのを止められない。C は欄が多く、後から足せる |
| 3 | 遅れて追う動きは？ | 遅れ(秒)の欄を付ける（初期値 0.2） | B：付けない（ぴったり）／C：決めた秒だけ後から同じ道をなぞる | ふわっと追うのが一番よく使う形。C は止まっていても後で動き、合わせにくい |
| 4 | 「押している間だけ」は？ | 欄「追う時」（いつも／左を押す間／右を押す間）。離すと元へ戻る | B：離した場所に残る／C：欄を作らない | 戻る形は予想しやすい。残る形は「つかんで運ぶ」と紛らわしく、後で別の欄にできる |
| 5 | 書き出しや、まだ動かしていない時は？ | 元の場所のまま（効果なし） | B：画面の中心にマウスがあるとして動く／C：書き出し用の位置の欄を作る | B は「寄る」の物が中央へ飛び、編集で置いた絵と違って見える |
| 6 | どこに付けて、一覧のどこに出す？ | 絵・文字の物と効果帯。「アニメーション効果」の一番下 | B：カメラ制御にも同時に／C：一覧に「マウス」の分類を作る | 振動などと同じ仲間。カメラは別の作りなので、後の小段が安全 |

注：左クリックは「話を進める」と兼ねる（段階7の決定5）。「左を押している間」は使えるが、クリック待ちで押すと話も進む。

## 10. やらないこと（後の段）

カメラ制御の帯、つかんで運ぶ（ドラッグ）、クリックで反応する・選ぶ、マウスの方を向く回転、キーボード・コントローラー、戦闘中の演出、マウスの動きの記録。
