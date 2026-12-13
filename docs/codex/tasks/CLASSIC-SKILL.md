# 原作式の技（kind `classic`）：原作の弾の仕組みを再現する汎用の技

- 作者の決定（2026-12-12）：案 A。**データが正本、Lua は同じ部品を呼ぶもう一つの書き方**。技ごとに部品の木を持ち、共通の部品は別の技の部品を参照する。後で作る技のエディター（今の `combat_skill_editor.gd` を育てる）でそのまま使え、再現した技が技の作り方のお手本になること。設計案は Claude Docs「原作式の技 設計案」。
- 目的：原作ヴァーレントゥーガの技（弾1つを大きさ・連射・扇・落下・次の技へのつなぎなどの項目で組み立てる仕組み）を、原作の値のまま Ex で動かす。原作のファイルは読まない（作品の JSON の欄として持つ）。
- 関係：能力・ダメージの式・属性・耐性・MP・状態異常は [BATTLE-VT-COMBAT.md](BATTLE-VT-COMBAT.md)（新方式 `"combat": "vt"`）を使う。召喚は BATTLE-SUMMON-SKILLS.md の `summon`、合図は BATTLE-HOOKS.md の `hooks`、状態は `effect_defs`。原作式の側で同じものを作り直さない。
- 根拠：原作の解析資料 Vahren.exe-research-open の `REF_SIMPLE_BATTLE_ENGINE.md` §5（行動）・§9（ダメージ）・§10〜11（技の連鎖と飛び道具）・§16（召喚と回復）。資料の本文はこのリポジトリに入れない。
- 他作品の画像・名前・数値はこのリポジトリに入れない。試験と見本は自作の名前と数値だけで作る。

## 用語（初心者向け）
- **部品**：弾1つぶんの設定。原作の `skill` 1つにあたる。技は部品の木で、入口の部品から「次の部品」をたどる。
- **コマ**：原作の時間の単位。1秒＝100コマ。Ex の戦闘は1秒30刻みなので、原作式の弾は1刻みに約3.3コマぶん進める。
- **px**：原作の距離の単位。1マス＝32px。
- **参照**：別の技の部品を名前で指すこと。何百の兵が使う斬撃などを1か所に書くため。

## 1. データの形

`battle_skills` の1件として持つ。今ある技の欄（`name`・`help`・`cast_lua`・`on_hit_lua`・`hooks` など）はそのまま使える。

```json
"bolt_sample": {
  "name": "見本の雷の矢",
  "kind": "classic",
  "help": "まっすぐ飛び、当たると小さく弾ける",
  "entry": "shot",
  "parts": {
    "shot": {
      "note": "矢をまっすぐ飛ばす（当たると spark を出す）",
      "func": "missile",
      "attr": "thunder",
      "str": {"type": "attack", "pct": 100},
      "check": 300, "range": 320, "speed": 12,
      "w": 24, "h": 8, "image": "bolt",
      "next": ["spark"]
    },
    "spark": {
      "note": "当たった所で小さく弾ける範囲攻撃",
      "func": "missile",
      "str": {"type": "magic", "pct": 30},
      "speed": 0, "time": 20, "w": 48, "h": 48, "bom": true,
      "resize_interval": 2, "resize_w": 4, "resize_h": 4,
      "next": ["soldier_slash#cut"], "next_last": true
    }
  }
}
```

- `entry`：入口の部品名（必須）。`parts`：部品の名前 → 部品（1〜256 件）。部品名は英数字と `_`（1〜48 文字）。
- 部品を指す所（`next`・`next2`〜`next4`・`pair_next`・`just_next`）は、同じ技の部品名、または `技ID#部品名`（別の技の部品）。指した先が無い → 読み込みで誤り。部品の輪（自分に戻る）は許し、実行時に1つの技から出る弾の数の上限で止める。
- `next_first`・`next_last`・`next_order`・`joint_skill` は真偽の欄（「いつ次の部品を出すか」などの切り替え）。
- `note`：部品の一行の説明（エディターと「Lua で書くと」に出る）。任意、200 文字以内。
- 数値は原作の単位（px・コマ・%）。真偽は `true/false`（原作の `on/off` は変換で直す）。
- 原作と同じ欄の名前を使う。欄の一覧は §3。

## 2. 動き方（C++、REF_SIMPLE_BATTLE_ENGINE §5・§11 に合わせる）

### 2.1 技を使う（持ち主の行動の回）
1. 発動の条件：`mp` が足りる、`gun_delay` の待ちが残っていない、目標との距離（当たりの四角の中心どうし）が `range_min < 距離 ≤ check`。`cast_lua` があれば最後にそれ。
2. 使えたら：`mp` を減らす、`delay`・`gun_delay`・`slow_per`／`slow_time` を持ち主に書く、`slide` があれば撃ち手を動かす。
3. 入口の部品を `rush` 回（0 なら1）出す。`rush_interval` コマずつずらし、`rush_degree`・`rush_random_degree` で角度をずらす。
4. `func`：`sword`＝隣の敵がいるときだけ、`missile`＝弾、`heal`＝回復（§3 段階3）、`summon`・`status`＝段階6。

### 2.2 弾の1コマ
```
終わっていれば消す
wait_time コマ待つ
大きさ・透明度の変化（resize 系。当たりの四角も変わる）
動く（speed・homing・start_degree・movetype）。進んだ距離に |speed| を足す
経過が time を超えた、または進んだ距離が range 以上 → 終わり（next_last の部品を出す）
next_interval があり 経過 % next_interval == 0 → 次の部品を出す
当たりを調べるコマか：
  動く弾（speed≠0）：経過 ≥ damage かつ（hard==0 か 経過 % hard == 0）
  止まった弾（speed==0）：hard≠0 なら 経過 % hard == 0、hard==0 なら 経過 == damage+1 の1回
  damage < −1 なら調べない（演出だけ）
当たり：bom なら範囲の全員、でなければ最初の1体
  1回の当たり：damage ≥ 0 かつ str があればダメージ（BATTLE-VT-COMBAT の式）
               next_interval==0 で next_first でなければ、当たった所から次の部品
               onehit なら終わり。hard==0 なら終わり（貫かない）
```
- 次の部品を出す時：`next_first`＝最初のコマ、`next_interval`＝その間隔ごと、`next_last`＝終わるとき、どれでもない＝当たったとき。`next`・`next2`〜`next4`・`pair_next`・`joint_skill` の違いは段階2で解析資料と照らして決め、試験に書く。
- 原作のコマは整数で数える。Ex の1刻みの間に `floor(累計秒 × 100)` まで進め、刻みをまたいでもコマ数がずれないようにする。
- 弾の更新順は作られた順（番号）。辞書の並びに頼らない。
- 位置は内部で px のまま持ち、表示と他の仕組みに渡すときに ÷32 でマスに直す。高さはその場の地面に置く（Ex の高さ補正はダメージの式の側で掛かる）。

### 2.3 動きの型（movetype、段階4 #1495）
公開されている原作の作り方の説明を元にした。式の細かい所は解析で確かめていないので「仮」。
- 省略＝まっすぐ（§2.2）。`homing2` は `start_degree` でずらした向きから目標へ1コマに最大その角度だけ直し、向きが合ったらまっすぐ。
- `throw`：出た所から落ちる所（発動の時の目標の位置）へ `speed` px/コマで進み、高さは放物線。山の高さは距離 × `height`%（0 は 50%）で、`throw_max`（省略 160px）で止める。
- `arc`：出た所と落ちる所を直径にした半円を `speed` 度/コマで進む。高さは半円の高さ ×（1 + `height`/100）。
- `drop`：`speed` が正なら目標の所の高さ `height` px から `speed` px/コマで落ちる。負なら地面から `height` まで上がる。`drop_degree` は落ちてくる向き（見た目だけ）。
- 落ちる型（throw・arc・下へ落ちる drop）は空中では当たらず、終わりもしない。落ちたコマに1回当たり（`hard`≠0 なら落ちてから `hard` コマごと）、`time` は落ちてからのコマ数。`range` では終わらない。
- `circle`：持ち主の中心のまわりを、円の上を `speed` px/コマで回る。始めの半径 `circle_radius`（省略 32）、向き `circle_spin`（1 左・2 右・省略ランダム）、`height` は1周ごとに伸びる半径。持ち主が動けばついて行く。
- `swing`：持ち主の中心を軸に、`start_degree` でずらした向きから目標の側へ `speed` 度/コマで振り、回った角度が `range` 度で終わる。弾は持ち主から `h` の半分の所。当たりの四角は回さない（仮）。
- 変化（resize_*）：`resize_start`（値ごとに `resize_*_start` で上書き）から `resize_interval` コマごとに `resize_w`・`resize_h`（px）・`resize_a`（不透明度）・`resize_s`（速さ px/コマ）を足し、`resize_*_min`・`resize_*_max` で止める。`resize_reverse` コマごとに足す向きを入れ替える。
- 原作の値（速さは 1/100 px など）からの換算は変換する側で行い、Ex のデータは px・度・コマで持つ。

### 2.4 撃ち手の動きと相殺（段階4c #1690）
公開されている原作の作り方の説明を元にした「仮」。
- `slide`：技を使えたとき、撃ち手が `slide` px 滑る（正＝目標の側、負＝反対）。`slide_speed` px/コマ（省略 4）、`slide_delay` コマ遅れて始まる。`slide_stamp` が無ければ滑った分だけ元の所へ戻り、あれば滑った先に留まる。行けない所に当たったら止まり、留まらない型は戻る。
- `forward`：技を使いながら目標へ近づく（触れるまで。隊が待機中なら近づかない）。
- `follow`：`rush` の2発目からは先頭の弾の後ろ（何発目か × 間）に並び、先頭と同じ向きへ進む。間は数を書けばその px、`on` なら弾の幅・高さの大きい方。先頭が消えたら自分で進む。
- 相殺：`offset` に一覧（属性の名前、または武器の名前）を書いた弾は、違う陣営の弾で、その属性（`attr`）か武器の名前（`offset_attr`）が一覧にあり、`offset` を持つものと四角が重なると打ち消し合う。`offset = on` は相殺されるだけ、書かなければ相殺しない・されない。打ち消し合うと両方消えるが、`hard2` が相手より強い弾は消えずに進む。消えた弾は `collision` の部品をその所から出す。
- 武器の名前は文字から決めた番号（印）にして C++ に渡す。

### 2.5 倒したときに出す部品（段階6 #1587）
公開されている原作の作り方の説明を元にした「仮」（解析資料には無い）。
- `afterdeath`：この部品の当たりで相手を倒したとき、撃ち手の所（撃ち手が居なければ弾の所）から倒した所へ向けて、並べた部品を出す。
- `afterdeath_kind`：普通のユニットにはいつも出る。1 なら召喚物、2 なら物（建物など）を倒したときにも出す。3 は両方。原作の `afterdeath = 名前*数` の数にあたる。
- `afterdeath` と `collision` で出す部品は、`rush` を見ずに1発だけ出し、`func` に関わらず飛び道具として動く（原作の決まり）。召喚などを出したいときは、その部品の `next` でつなぐ。
- 出た弾は倒した弾と同じ発動の組に数える（弾の数の上限）。

### 2.6 召喚（段階6 #1583）
解析資料（REF_SIMPLE_BATTLE_ENGINE §16.1、REF_UNIT_EXP_SUMMON §9）と公開の説明を元にする。分からない所は「仮」。
- **作りの決め事（2026-12-13、作者の不在中におすすめの A 案で決めた。#1583 に理由）**：今の召喚の仕組み（`summon_wave`）とは別に、C++ が直接出す。召喚の設定の大きな計画（BATTLE-SUMMON-SKILLS.md）ができたら、つなぎ直す。
- 呼ぶ兵種：`add`（兵種 ID 1つ）があればそれ。無ければ `add2`（候補、カンマ区切りか配列）から、`next_order` なら i 番目（i を候補の数で割った余り）、そうでなければ1体ごとに乱数で1つ。無い兵種 ID は飛ばす。
- 数：`rush`（0 なら 1）。1回の召喚で1つの部隊になり、先頭が隊長。呼び手と同じ陣営。
- 使えない条件：`check` があるのに目標が居ないか遠い、戦場のユニットが 500 以上（原作の既定）、`special` が 0 で呼んだ数（戦闘中の合計。倒れても減らない）が兵種の `summon_max`（既定 12、実機で見た値。仮）以上。今の召喚物（`summon_wave` で出たもの）は呼ばない（Ex の決まり）。
- 出す所：向きは目標への8方向（目標が無ければ向いている方）。`check` があれば目標の中心から、その向きへ 32px（目標の向こう側）。無ければ自分の中心から、その向きへ `range` px（0 なら 32px、仮）。斜めの向きは成分 ±1（仮）。その所がふさがっていれば、まわり1〜3マスの空いた所。
- 出る時：技を使った刻みの終わり。次の刻みから動く。
- 強さ：レベル＝呼び手のレベル × `summon_level` %（0 なら 100%。四捨五入、1 以上）。呼び手のレベルは成長のある戦闘ならその値、無ければ部隊の `leader_level`。兵種の伸び（`growth` など）でその能力にする。
- 呼び手が倒れたら、その人が原作式の技で呼んだ生きているユニットも倒れる（原作 0x575A60）。
- 呼んだユニットの稼いだ経験は、今の召喚と同じく呼び手の本人へ回る（`summon_sources`）。
- まだ入れていないもの：召喚の部品の `time`（作者のデータで 190 回使われているが、意味が解析資料に無い）、召喚の部品の `next`、呼んだユニットが持つ原作式の技、Lua からの召喚。

### 2.7 能力を上げる技（段階6 #1584）
公開の説明（skill 構造体の func=status、リーダースキル・アシストスキル）を元にする。分からない所は「仮」。
- **データの形（仮）**：原作では兵種の技の一覧に func=status の技を並べる。Ex では兵種（または部隊の隊長の `leader_classic_status`）の欄 `classic_status` に、その技の欄（`type`・`attr`・`add2`・`time`・`direct`・`yorozu`）を辞書で並べる。変換の道具が原作の技をここへ写す。弾を出す技（`classic` の部品）とは分ける。
- `type`：0＝リーダー（部下に効く、既定）、1＝個人（自分だけ）、2＝部隊（隊長のときの自分と部下）、3＝アシスト（自分の隊長に効く）。
- `attr` と `add2`：上げる能力。hp・mp・attack・defense・magic・magdef・speed（新方式では行動の速さ）・dext・move（移動の速さ）・hprec・mprec は `time` % 上げる（10 なら 110%、−100 なら 0。下は 0 まで。公開の説明は「125 なら 125%」だが、作者のデータの 79 個の技のうち 74 個が 100 以下で、上げる % と読まないと能力が下がるので、こちらにした。原作の実行ファイルでも、技の説明文が direct でなければ「上昇率：time%」、direct なら「上昇値：time」と出す（0x5A3121）。計算そのものの所はまだ読んでいないので仮）。`direct` が on なら `time` を足す。状態・属性の耐性（poi・para・ill・conf・sil・stone・fear・ユーザー属性）と summon_max は `time` を足す（耐性は 100 なら 10、−100 なら 0、0〜10 に収める）。`yorozu`（`能力*値` の並び）に書いた能力はその値を使う。
- 効く時：戦闘の始めに、効く人の兵種の値を変えた写しの型を作る。戦闘中は変わらない（隊長が倒れても残る。仮）。部品が2つ以上なら、% は掛け合わせ、足す数は足し合わせる（仮）。
- まだ入れていないもの：`training`・`movetype`（と `add`）、`value`（作者のデータで多く使われているが、意味が公開の説明に無い）、旧方式の作品の mp・magic などの欄、戦闘中の召喚で出たユニット。

### 2.8 yorozu（補足の設定、段階6 #1585）
公開の説明（skill 構造体の yorozu）を元にする。`名前*数` をカンマで並べる（辞書でもよい）。
- 弾の技：`type`＝回る向き（`circle_spin`）、`radius`＝回る半径（`circle_radius`）、`thm`＝投げる山の高さの上限（`throw_max`）。同じ意味の欄が書いてあればそちらを使う。
- 能力を上げる技：能力ごとの値（§2.7）。
- ほかの名前（special の技で使うものなど）は保存だけ。それぞれの段階（#1586 など）で読む。

### 2.9 必殺技（special、段階6 #1586）
解析資料（REF_SIMPLE_BATTLE_ENGINE §5.1 の 0x57BC10、途中まで）と公開の説明を元にする。分からない所は「仮」。
- 値：`on`＝1、数＝1回の戦闘で使える回数、100 以上＝何回でも。`off` や読めない値（`@` など）＝0（必殺技でない）。
- 使える条件：使った回数が special 未満（100 未満のとき）。召喚でない技は、撃ち手の体力が最大の半分を切ってから（原作ではコンピュータの陣営の決まり。Ex にはまだ人が必殺技を出す操作が無いので、両陣営に当てる。仮）。
- 召喚の技では、0 以外なら召喚の数の上限（summon_max）を見ない（§2.6）。
- 使った回数はユニットごとに数え、途中保存（版35）に残す。
- まだ入れていないもの：原作の距離の条件（`check + 64` との比べ方、解析の続きが未読）、人が出す操作、カットイン・せりふ。

### 2.10 wave（波のように進む、段階6 #1588）
解析資料に無かったので、作者の PC の原作の実行ファイル（Vahren.exe ver0.67）を Ghidra と objdump で読んで確かめた（読む所 0x59D2A0、弾を作る所 0x548F05、1コマの動き 0x54D1F7）。
- 読み方（並びの順に読み、後に書いたものが勝つ）：数だけ＝mode 1（左右に振る）、`on*数`＝mode 1 で始めの向きを数の符号にする（oneside 100）、`free*数`＝mode 2（自由）。数は 1コマに変える角度 ×100（100 で 1 度）。`hold`・`interval`・`oneside`・`fix` は数のまま、`min`・`max` は角度 ×100、`rotate` は絵を回す（見た目だけ）。知らない名前は数として読む（読めなければ 0）。
- 弾を作るとき：0〜99 の乱数が oneside より小さければ、向きは数の符号。そうでなければ乱数で ±。mode 1 は −向き × 90 度（片側の端）から始める。fix が 1 以上なら 0 度から。
- 1コマ：もとの向き（homing で変わる）を今のずれだけ回して進む（原作の角度は画面で左回り）。その後でずれを変える。
  - mode 1：|数| ＋ min〜max の乱数を、向きの側へ足す。±90 度を超えたら、0〜99 の乱数が hold 以上のとき向きを変えて端に止める。
  - mode 2：数 ＋ min〜max の乱数を、向きの側へ足す（端は無い）。interval が 0 か、経過のコマが interval で割り切れるとき、0〜99 の乱数が hold 以上なら向きを変える。
  - 経過のコマが fix より小さいあいだは、ずれを 0 に戻す。
- まっすぐ進む弾（movetype を書かない弾）だけに効く。
- まだ入れていないもの：rotate の絵の向き（#1689 の描き方の側）、原作で wave を止める印（弾の +0x194、意味が未確認）。

### 2.11 ray・force_ray（射線、段階6 #1589。見た目だけ）
原作の実行ファイルで確かめた（読む所 0x59F2B0、弾を作る所 0x5489AB）。
- `ray = α,R,G,B`：前から順に、上の8ビットから1つの数にする（α が一番上）。0 なら射線なし。`force_ray = on`：どちらの側でも出す。
- 原作は、色が 0 でなく、force_ray か、撃った人が人の操作する側（ユニットの印か勢力の印）のときに、弾に「射線あり」の印を付ける。
- Ex では、C++ は弾ごとに「射線があるか・出た所・色・force_ray」を返す（`get_classic_shot_rays`、`get_classic_shots` と同じ順）。どちらの側が人の操作かを見て線を描くのは、弾の描き方（#1689）の側。
- 当たりや動きには関わらない。照合値も変わらない。
- まだ確かめていないもの：線の始まり（今は弾の出た所）・終わり・描く長さ。原作の描く所はまだ読んでいない。

### 2.12 afterhit（当たったときに出す部品、#1754）
原作の実行ファイルで確かめた（ユニットに当てる所 0x55ABB0、物に当てる所 0x55B080）。
- この部品が当たって、相手が倒れなかったときだけ、撃ち手から当たった相手へ向けて afterhit の部品を出す。出し方は afterdeath（§2.9 の前の倒したときの部品）と同じ（rush を見ず、func に関わらず飛び道具として動く）。
- 倒れたときは afterhit は出ず、afterdeath のほうになる。
- 相手の種類は問わない（召喚物・物にも出る）。公開の説明には「物には出ない」とあるが、原作の実行ファイルは物に当てる所でも出している。
- C++ では部品を指す一覧の番号 8。途中保存は版35の中（版は上げない）。Lua の shot{...} ではまだ書けない。

### 2.13 sound（効果音、#1776）
- `sound` には音の設定（`data/audio/audio.json`、手元だけの `data/audio/local/*.json`）の `sounds` の ID を書く。`@` と空は鳴らさない。
- 部品が出たとき（`spawn_part` で弾が1つ以上できたとき）に1回鳴らす。連射（rush）でも1回（仮。原作で1発ごとかは未確認）。
- C++ は部品に音の番号（`sound`、−1＝鳴らさない）を持ち、出た刻みに知らせ `EV_CLASSIC_SOUND`（a＝撃った人、value＝番号）を出す。番号は GDScript が戦闘ごとに出てきた順に決める。途中保存は版35の中（版は上げない）。
- GDScript は `play_classic_sounds` が真のとき（main.gd の戦闘画面）だけ、知らせを `view_events` の `{"type": "sound", "name": ID}` にし、main.gd が `Audio.se` で鳴らす。画面なしの戦闘では積まない。
- まだのこと：Lua の fire で出した部品の音、音の位置（左右の振り分け）。

## 3. 欄の一覧と段階

| 段階 | まとまり | 欄 |
|---|---|---|
| 2 | 基本 | func（sword・missile）、attr、str、str_ratio、damage、range、range_min、check、speed、w、h、time、homing、bom、mp、image、icon、sound、msg |
| 2 | 当たり方 | hard、onehit、knock、knock_power、knock_speed、slow_per、slow_time、attack_us、send_target、add、add_per |
| 2 | つなぎ | 部品を指す：next、next2、next3、next4、pair_next、just_next。真偽：next_first、next_last、next_order、joint_skill。数：next_interval、delay。gun_delay（名前*回数） |
| 2 | 弾の出し方 | rush、rush_interval、rush_degree、rush_random_degree、d360、start_degree、start_random_degree、start_degree_type、random_space、random_space_min、wait_time、offset、origin |
| 4 | 動きの型 | movetype（drop・swing・throw・arc・circle）、drop_degree、slide、slide_speed、follow、forward、height、ground、collision、homing2 |
| 4 | 見た目 | resize_*（a・w・h・s・x・y と start・min・max・interval・reverse）、anime、anime_interval、bright、color、rotate、alpha_butt、alpha_tip、flash、flash_image、shake |
| 3 | 回復 | func=heal、allfunc（回復の対象は解析 §16.2） |
| 6 | 大きな機能 | func=summon（`summon` の欄へ）、func=status（兵種の `classic_status` へ、§2.7）、yorozu（§2.8）、special（§2.9）、add_all、afterdeath、wave、ray、force_ray、cutin、picture |

- 知らない欄は読み込みで警告し、保存のときは消さずに残す（後の段階で効くようにするため）。
- 欄ごとの日本語の名前と一行の説明は、`combat_skill.gd` に表 `CLASSIC_FIELDS` として持つ（エディター・Lua 表示・検査が同じ表を使う）。

## 4. Lua の関数（段階5）

同じ部品を Lua から作れる。命中時・合図・発動条件の Lua の中で使う。
```lua
local cut = shot{ func = "missile", str = {type = "attack", pct = 100}, speed = 0, range = 80, damage = -3 }
cut:next{ shot{ str = {type = "attack", pct = 50}, bom = true, w = 48, h = 48 } }
fire(cut)                      -- 持ち主から目標へ撃つ
fire(cut, {at = hit_target()}) -- 相手の所から出す
```
- `shot{...}` の欄は §3 と同じ名前。`skill_part("技ID#部品名")` で保存済みの部品を取り出せる。
- エディターの「Lua で書くと」は、保存された技をこの形の文字にして出す（読み取り専用・写せる）。逆向き（Lua → データ）は作らない。
- 撃つ要求は Lua の中では貯めるだけ。Lua が終わった後に戦闘がまとめて出す（今の `status_apply` などと同じ）。

## 5. 段階（1 Issue につき 1 PR）

1. **保存の形と検査**（GDScript）：§1 の読み込み・検査・保存、`CLASSIC_FIELDS`、参照の解決、今の作品が変わらないこと。
2. **弾の基本**（C++）：§2 と §3 の段階2。BATTLE-VT-COMBAT の段階2（新方式の式）の後。
3. **回復**：func=heal。
4. **動きの型と見た目**：§3 の段階4。
5. **Lua の関数と「Lua で書くと」**：§4。
6. **大きな機能**：召喚・状態・yorozu・special・afterdeath・wave・ray など。1つずつ Issue を分け、BATTLE-SUMMON-SKILLS・BATTLE-HOOKS の取り込みの後。
7. **エディター**：部品の木・選んだ部品の欄・再生と Lua 表示の3列。イベントエディター関係のファイルは触らない。

## 6. 合格試験（自作の数値だけ）

- 段階1：§1 の見本を読み込み・保存・再読み込みして同じ。参照の先が無いと誤り、輪は通る、知らない欄は残る。`classic` を持たない作品の照合値が変わらない。
- 段階2：解析資料 §11 の当たりの規則ごとに1件ずつ（動く弾の hard、止まった弾の hard=0 で1回、damage −1 でダメージなし、−2 以下で調べない、onehit、bom、next_first・next_interval・next_last・当たったとき）。rush と角度。gun_delay・delay。1刻み30と原作100コマの換算で、2秒の間に出る弾と当たりの回数が期待どおり。
- 性能：原作式の弾2000発・ユニット500体で1刻みが今の試作06の基準を超えない（bench）。
- C++ を変えた段階は Linux `.so` と Windows `.dll` を作り直して同梱する。
