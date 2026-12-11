# ヴァーレントゥーガのスクリプト関数一覧と Ex との対応

作成 2026-12-11。成長④（#1362）で「経験値や技を Lua の汎用関数とスキルエディターで組める形」を考えるときの参考資料。原作と互換を取るためのものではなく、**どんな操作がそろっていると作者が困らないか**を見るための一覧。

## この資料の読み方（初心者向け）

- **関数**＝スクリプトに書く「命令」。`addLevel(mio, 3)` のように、名前のあとのかっこに**引数**（命令に渡す値）を書く。
- ヴァーレントゥーガ（以下 VT）の関数は大きく2種類ある。
  - **命令の関数**：何かを起こす（会話を出す、ユニットを足す など）。
  - **条件式の関数**：`if (…)` の中で使い、1（はい）か 0（いいえ）か数値を返す。
- 引数の書き方：`勢力`＝power の識別子、`領地`＝spot、`ユニット`＝unit/class の識別子、`数値変数`＝ゲームに保存されるフラグ、`@名前`＝文字変数（保存されない一時的な入れ物）。
- **Ex の列**
  - **○**：Ex に同じことをする手段がある（Lua 関数・エディターの部品のどちらでも）。
  - **△**：一部だけ、または別の形である。
  - **×**：まだない。
  - 括弧内は Ex 側の名前。`Lua戦略` は章の条件・章の変更の Lua（`scenario_event.gd`）、`Luaギミック` は戦闘のギミック開始条件、`ギミック:◯◯` はギミック台本のトラック（`gimmick_schema.gd`）、`演出` は演出エディターの部品（`cutscene_sample.gd`）、`Lua技` は技の発動・命中・周期 Lua。

### 出典

すべて「ヴァーレントゥーガまとめwiki」（atwiki）。2026-12-11 に閲覧。wiki は有志のまとめで、版（主に 7.01）によって違うことがある。説明は要約で、原文の写しではない。

| 略号 | ページ |
|---|---|
| [A] | [関数（イベントの設定）](https://w.atwiki.jp/vahren_ency/pages/534.html) |
| [B] | [関数（イベントの設定２）](https://w.atwiki.jp/vahren_ency/pages/696.html) |
| [C] | [関数（戦闘シーン）](https://w.atwiki.jp/vahren_ency/pages/944.html) |
| [D] | [if～elseと条件式関数](https://w.atwiki.jp/vahren_ency/pages/399.html) |
| [E] | [関数（文字変数への代入）](https://w.atwiki.jp/vahren_ency/pages/614.html) |
| [F] | [関数（ワールドマップの構築）](https://w.atwiki.jp/vahren_ency/pages/533.html) |
| [G] | [戦闘イベントの作成](https://w.atwiki.jp/vahren_ency/pages/866.html)・[戦闘中イベントの発生](https://w.atwiki.jp/vahren_ency/pages/832.html)・[event 構造体](https://w.atwiki.jp/vahren_ency/pages/803.html)・[story 構造体](https://w.atwiki.jp/vahren_ency/pages/667.html) |
| [H] | [最新版の更新詳細](https://w.atwiki.jp/vahren_ency/pages/1028.html)・[シナリオ製作講座](https://w.atwiki.jp/vahren_ency/pages/411.html) |

リポジトリ内の既存資料：[参照作品と本作で作れる戦闘・イベントの比較](2026-12-05_vt-battle-and-script-capabilities.md)（場面単位の比較）。Vahren.exe-Extensions 側には関数一覧の資料はなかった（DLL 拡張の資料のみ）。解析リポジトリ Vahren-exe-Research-Lab はこのセッションから読めなかったため使っていない。

---

## 1. 構文（文の書き方）[D][G]

| 構文 | 説明 | Ex |
|---|---|---|
| `if (条件) {…} else if {…} else {…}` | 条件で分ける | ○（Lua の if。章の流れは「Lua条件」ノード） |
| `while (条件) {…}` ＋ `continue()` `break()` | 繰り返し | ○（Lua の while / for） |
| `rif (条件) {…}` | 戦闘中、条件を満たすたびに何度も実行 | △（ギミックの開始条件は一度きり。繰り返しは台本を分ける） |
| 演算子 `+ - * / % == != < > <= >= && \|\|` | `%` は「百分率」（`v % 75`＝vの75%） | ○（Lua の演算子。`%` は剰余で意味が違う） |
| 文中記号 `$` `@` `#` `&変数&` | 改行・クリック待ち・変数の埋め込み | △（演出のテキスト。変数の埋め込みは未確認） |

## 2. イベントの呼び出し・進行 [A][G]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `call` / `event` | (イベント) | イベントを呼ぶ | ○（章のノードをつなぐ） |
| `event` | (イベント, 赤の勢力, 青の勢力) | 戦闘イベントに入る | ○（「戦闘」ノード） |
| `routine` | (イベント) | サブルーチンとして呼ぶ（戦闘中はこれ） | △（演出の参照で入れ子再生） |
| `return` | () | イベントを抜ける | ○（「結末」ノード／Lua の return） |
| `battleEvent` | (イベント) | 戦闘中イベントを有効にする | ○（地図のギミック台本） |
| `next` | () | 戦闘イベントの事前処理の後に書く | ×（不要な仕組み） |
| `win` | () | 戦闘を抜ける | ○（ギミック:戦闘の勝敗を決める） |
| `wait` | (フレーム数) / () | 待つ（50で約1秒）／移動・スクロール完了まで待つ | ○（演出の時間軸） |
| `save` | () | 自動セーブ | △（保存はある。台本から呼ぶ命令はない） |
| `terminate` | () | タイトルへ戻る | × |
| `setGameClear` | ([on]) | クリア扱いにする | △（「結末」ノード） |
| `exit` | ([文章\|0]) | クリア表示して閲覧モードへ | × |
| `title` / `title2` | (文章, y) | 大きな題字（Game Over など） | △（演出のテキストで作れる） |

## 3. テキスト・会話・選択肢 [A][H]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `msg` / `msg2` | (文章) | 下／上に文章を出す | ○（演出：テキスト・窓） |
| `talk` / `talk2` | (ユニット, 文章) | 顔絵と名前つきで話す | ○（「会話」ノード） |
| `chat` / `chat2` | (ユニット, 顔画像, 文章) | 顔絵を差し替えて話す | ○（立ち絵の表情） |
| `erase` | () | 文章窓を消す | ○ |
| `font` | (フォント, 大きさ, 太字斜体) / () | 字体を変える／戻す | △（縁取り・色はある。字体切替は未確認） |
| `fontc` | (赤, 緑, 青) / () | 文字色を変える／戻す | ○（テキストの色） |
| `dialog` / `dialogF` | (文章) / (ユニット, 文章) | 小窓で知らせる | △（演出で代用） |
| `select` | (数値変数, 文章) | はい／いいえ | ○（「選択肢」ノード） |
| `choice` | (数値変数, 選択肢…) | 複数の選択肢 | ○（「選択肢」ノード・`choice_result`） |
| `choiceTitle` | (文章) / () | 選択肢の見出し | ○（演出の選択画面） |

## 4. 画面の演出 [A]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `bg` | (画像[, on]) | 背景を替える | ○（演出：背景） |
| `fadeout` / `fadein` | ([フレーム数]) | 黒く消す／戻す | ○（演出：画面の色） |
| `shake` | ([フレーム数, 強さ]) | 画面を揺らす | ○（カメラの揺れ・ギミック:画面の揺れ） |
| `darkness` | (A, R, G, B) / () | 画面に色をかける | ○（画面の色） |
| `shadow` | (向き, 色…, 濃さ) / () | 陰影をかける | △（一部白黒・発光・ゆがみ） |
| `hideBlind` / `showBlind` | () | 視界制限を戻す／外す | × |
| `image` / `face` / `picture` / `picture2` | (画像, x, y[, 重なり, フェード, 幅, 高さ, 透明度]) | 画像・顔・立ち絵を出す | ○（立ち絵・背景） |
| `image` 等（引数1〜2） | (画像[, フェード]) | 出した画像を消す | ○ |
| `showChara` / `hideChara` / `reverseChara` | (イメージ, x, y…) | ドット絵を出す・消す・反転 | ○（コマ送りの絵） |
| `showPicture` | (イメージ, x比率, 位置) | 立ち絵を出す | ○ |
| `doskill` | (技, x, y, 角度, 画面座標か) | 画面上で技を撃つ（演出用） | △（戦闘中は技を撃てる。演出の中では未確認） |
| `worldSkin` | () | 領地まわりの明るさを更新 | ×（不要） |

## 5. カメラ [A]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `scroll` / `scroll2` | (ユニット\|領地) / (x, y) | そこへ動かす（位置を覚える／覚えない） | ○（演出：カメラ） |
| `backScroll` | () | 覚えた位置へ戻る | △ |
| `scrollSpeed` | (数値) | 動く速さ | ○（キーフレームの間隔） |
| `locate` | (ユニット\|領地) / (x, y) | すぐ移動 | ○ |
| `zoom` | (数値) | 拡大・縮小 | ○ |
| `focus` | (ユニット) / () | ユニットを追い続ける／やめる | × |

## 6. 音 [A]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `playSE` | (ファイル) | 効果音 | ○（演出：音、ギミック:音） |
| `playBGM` | (ファイル) / () | 曲を流す／元の曲へ戻す | ○ |
| `stopBGM` | () | 曲を止める | ○ |
| `volume` | (数値) | 音量 | ○ |
| `playWorld` / `playBattle` | () | 地図用／戦闘用の曲 | △ |
| `loopBGM` | (ファイル…) | ランダム順に流す | × |
| `setWorldMusic` / `resetWorldMusic` | () | 地図曲の目印を入れる／消す | ×（不要） |

## 7. 世界地図（領地・道）[A][F][B]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `showSpot` / `hideSpot` | (領地) | 領地を出す／隠す | ○（`set_base_visible`・`reveal_fortress`） |
| `linkSpot` | (領地, 領地[, 絵, 透明度]) | 道でつなぐ | ○（`add_road`・`open_road`） |
| `hideLink` | (領地, 領地) | 道を消す | ○（`set_road_open(…, false)`） |
| `linkEscape` / `hideEscape` | (領地, 領地…) | 退却線をつなぐ／消す | ○（`set_retreat_route`） |
| `spotmark` | (領地\|勢力\|ユニット[, 色]) / () | 地図に印を付ける／消す | × |
| `changeSpotImage` | (領地, イメージ) | 領地の絵を替える | △（`redevelop_town`） |
| `changeMap` | (領地, 地図) | 戦場の地図を替える | ○（`set_battlefield`） |
| `changeCastle` | (領地, 0〜2) | 攻城戦にするか | △（拠点の種類で決まる） |
| `changeDungeon` / `setDungeonFloor` | (領地, ダンジョン) / (ダンジョン, 階) | ダンジョンを替える | ×（ダンジョンなし） |
| `setGain` / `addGain` | (領地, 数値) | 経済値 | ○（`set_base_income`・`add_base_income`） |
| `setCastle` / `addCastle` | (領地, 数値) | 城壁値 | ○（`set_base_fortification`） |
| `setCapa` / `addCapa` | (領地, 数値) | 駐留できる数 | ○（`set_garrison_capacity`） |
| `resetZone` | () | ゾーン制をやめる | ×（ゾーン制なし） |

## 8. 勢力・外交 [B]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `addPower` | (勢力) | 勢力を登場させる | ○（`activate_faction`） |
| `erasePower` | (勢力) | 勢力を滅ぼす | △（`merge_factions` で吸収） |
| `unionPower` | (勢力A, 勢力B) | AにBを併合 | ○（`merge_factions`） |
| `addSpot` | (領地[, 勢力]) | 領地を出す／勢力に足す | ○（`transfer_base`） |
| `removeSpot` | (領地) | 中立に戻す | △ |
| `changeMaster` | (ユニット) | 勢力の主にする | ○（`set_faction_leader`） |
| `changePlayer` | (ユニット) / () | 操作する人を替える／観戦 | × |
| `changePowerFlag` / `changePowerName` | (勢力, 文字列) | 旗・名前を替える | × |
| `changePowerFix` | (勢力, off/on/home/hold/warlike/freeze) | CPU の攻め方 | × |
| `setPowerHome` | (勢力[, 領地]) | CPU が攻める先 | × |
| `setLeague` / `resetLeague` | (勢力, 勢力, ターン) | 同盟する／やめる | ○（`set_faction_relation(…,"allied")`） |
| `setTruce` / `resetTruce` | (勢力A, 勢力B, ターン) | AがBを攻めない（片方向） | ○（`set_timed_truce`） |
| `setDiplo` / `addDiplo` | (勢力, 勢力, 数値) | 友好度 | ×（友好度なし） |
| `setEnemyPower` / `resetEnemyPower` | (勢力A, 勢力B, ターン) | 共通の敵にする | × |
| `setArbeit` | (勢力, ユニット, ターン) | 傭兵契約 | ○（`set_mercenary_contract`） |
| `setTraining` / `addTraining` / `setTrainingUp` / `addTrainingUp` | (勢力, 数値) | 訓練の上限・伸び | × |
| `setBaseLevel` / `addBaseLevel` | (勢力, 数値) | 兵の底上げレベル | × |
| `addPowerMerce2` / `erasePowerMerce` | (勢力, ユニット…) | 雇える兵を足す／消す | ○（`set_faction_hire_rule`） |
| `addPowerStaff2` / `erasePowerStaff` | (勢力, クラス…) | 隊長になれる種類 | × |
| `addPowerMerce` / `addPowerStaff` | 同上 | 旧版（非推奨） | — |
| `setMoney` / `addMoney` | (勢力\|ユニット, 数値) | 資金 | ○（`set_/add_faction_money`・`set_/add_person_money`） |

## 9. 人材・ユニット（戦略）[B]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `addUnit` | (ユニット, 勢力\|領地\|ユニット[, roam]) | 人材を出す・移す・放浪させる | ○（`transfer_person`・`move_person`） |
| `eraseUnit` / `eraseUnitTroop` / `eraseUnit2` | (ユニット) 等 | 人材を消す（死亡扱い） | × |
| `roamUnit` / `roamUnit2` | (ユニット[, 領地]) | 放浪させる | △（所属を空にする） |
| `addLoyal` | (ユニット, 数値) | 忠誠 | ×（忠誠なし） |
| `addMerits` | (ユニット, 数値) | 戦功 | ○（`add_person_merits`） |
| `addTrust` | (ユニット, 数値) | 信用 | ○（`add_person_trust`） |
| `setDone` | (ユニット, on/off) | 行動済みにする | × |
| `changeClass` | (ユニット, クラス) | 転職 | ○（`set_person_combat_form`） |
| `changeRace` | (ユニット, 種族) | 種族を替える | × |
| `addLevel` / `setLevel` | (ユニット, 数値) | レベルを上げる／決める | △（`set_person_level` のみ。足すのは `person_level()+n`） |
| `addStatus` / `setStatus` | (ユニット, hp/mp/attack/…, 数値) | 能力値を足す／決める | ○（`set_person_battle_bonus`） |
| `addSkill` / `addSkill2` | (ユニット, 技…) | 技を後ろ／前に足す | △（技は1つを差し替え：`set_person_combat_form`） |
| `eraseSkill` | (ユニット[, 技…]) | 技を消す | △ |
| `addFriend` / `eraseFriend` | (ユニット, 種類…) | 部下にできる種類 | × |

## 10. アイテム・内政画面 [A][B][E]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `entryItem` / `exitItem` | (アイテム) | 店に並べる／外す | ×（アイテムの店なし） |
| `addItem` / `eraseItem` | (アイテム) | 倉庫に足す／減らす | × |
| `equipItem` | (ユニット, アイテム[, on]) | 装備させる | △（装備の補正はある。台本からは未確認） |
| `reloadMenu` / `showPolitics` / `showParty` / `showDungeon` | (on/off) 等 | 内政画面を出す・隠す | × |
| `setPM` / `storePM` | (内政ユニット, 雇用リスト) | 内政で雇える種類 | × |
| `ppl1` | () | 内政ユニットの整理 | ×（不要） |
| `personal_battle = on/off` | 代入 | 戦場下の部隊窓の形 | ×（不要） |

## 11. 戦闘中の命令 [C][G]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `resetTime` | () | 戦闘の時計を0に | × |
| `setLimit` / `addLimit` | (数値) | 制限時間を決める／増減 | ○（ギミック:戦闘の残り時間を変更） |
| `openGoal` / `closeGoal` | () | ダンジョン出口 | × |
| `addTroop` | (ユニット, x, y, 向き, 陣営) | その場に部隊を出す | ○（ギミック:予備隊を登場させる） |
| `eraseTroop` / `removeTroop` | (ユニット) | 部隊を消す | △（ギミック:人材の部隊を撤退させる） |
| `moveTroop` / `moveTroopFix` | (ユニット, x, y, 向き) | 道を探して移動（Fix は戦わず強行） | △（ギミック:人材の部隊を移動。区域の中央へ） |
| `moveTroop` | (ユニット, 追う相手) | 追いかける | ○（ギミック:人材の部隊を追従させる） |
| `smoveTroop` / `smoveTroopFix` | (ユニット, x, y \| 相手) | まっすぐ移動 | × |
| `freeTroop` | (ユニット) | 目標を外して普通に戻す | ○（ギミック:部隊の追従を解除する） |
| `haltTroop` / `stopTroop` | (ユニット) | 目標を外して止める | ○（ギミック:部隊の待機・解除） |
| `shiftTroop` / `shiftTroop2` | (ユニット, dx, dy) / (ユニット, 距離, 角度) | 少しずらす | × |
| `unctrlTroop` / `ctrlTroop` | ([ユニット]) | 操作できなくする／戻す | ○（ギミック:部隊の操作権） |
| `activeTroop` / `sleepTroop` | (ユニット) | 動き出させる／眠らせる | ○（部隊の待機・解除） |
| `formTroop` | (ユニット, 0〜2) | 隊形（方陣・横列・縦列） | × |
| `retreatTroop` | (ユニット) | 退却させる | ○（人材の部隊を撤退させる） |
| `speedTroop` | (ユニット, 数値) | 移動の速さ | △（`set_person_battle_bonus(…,"speed")` は戦闘前） |
| `skillTroop` | (ユニット, 技[, on\|dead_ok]) | 技を撃たせる（全員／倒れた位置から） | ○（ギミック:人材の技を使う・戦闘不能地点から発技） |
| `aimTroop` | (ユニット, x, y \| 相手) / (-1,-1) | 狙う場所・相手を決める | ○（ギミック:区域を狙って技を使う） |
| `addSkill` / `addSkill2` / `removeSkill` | (ユニット, 技) | 戦闘中に技を足す・消す | △（覚醒で兵種と技をまとめて替える） |
| `storeAliveUnit` | (種類, @変数) | 生きているユニットを集める | × |
| 部隊の `active = never/rect/range/time/troop`（＋`2` 版） | 設定 | 動き出す条件 | △（ギミックの開始条件＋待機解除で作る） |

## 12. 条件式の関数（戦略・全般）[D]

| 関数 | 引数 | 返す値 | Ex |
|---|---|---|---|
| `yet` | (イベント) | まだ起きていなければ 1 | ○（章の進み具合で判断） |
| `rand` | () | 0〜99 の乱数 | △（地形 Lua だけ `math.random`） |
| `count` / `has` / `reckon` / `equal` | (@変数, …) | 文字変数の数・含むか・一致か | ○（Lua の表・文字列） |
| `ptest` | (領地, 内政ユニット) | 内政ユニットの数 | × |
| `getMode` | () | 難易度（0〜3） | × |
| `isScenario` | (シナリオ) | そのシナリオか | ×（作品ごとに別） |
| `isGameClear` / `isPeace` | () | クリア状態か | × |
| `isWatching` | () | 観戦中か | × |
| `isWorld` / `isEvent` / `istoWorld` | () | 地図の場面か戦場か | △（Lua の種類で分かれている） |
| `isWorldMusicStop` | () | 地図曲の目印 | ×（不要） |
| `isNewTurn` / `isPlayerTurn` / `isPlayerEnd` / `isComTurn` | ([勢力]) | 手番の始まり・終わり | △（章の条件は月の切り替えで評価） |
| `isPlayer` / `isNpc` | (勢力\|ユニット…) | プレイヤーか CPU か | △（`faction_id()` と比べる） |
| `isAlive` | (勢力\|ユニット…) | 全員生きているか | ○（`faction_is_active`） |
| `isEnable` | (ユニット) | 登場中か | △（`person_faction`） |
| `isTalent` / `isMaster` / `isLeader` / `isVassal` / `isRoamer` / `isRoamLeader` / `isArbeit` / `isDone` | (ユニット) | 人材か・主か・隊長か・陪臣か・放浪か・傭兵か・行動済みか | △（傭兵は `mercenary_contract_months`、放浪は `person_faction()==""`） |
| `isEnemy` / `isFriend` | (A, B) | 違う／同じ勢力か | ○（`base_owner`・`person_faction` を比べる） |
| `isJoin` | (勢力, 勢力) / (領地, 領地[, on]) | 隣り合うか・つながるか | △（`road_is_open`） |
| `isNext` | (領地, 領地[, 距離]) | 何マス以内か | × |
| `isWar` / `isInvade` | (勢力…) | 戦ったことがあるか／攻めた側か | × |
| `isLeague` | (勢力, 勢力) | 同盟中か | ○（`faction_relation`） |
| `getTurn` | () | 何ターン目か | ○（`year()`・`month()`・`season_id()`） |
| `countPower` | () | 残っている勢力の数 | × |
| `countSpot` / `countForce` / `countGain` / `countMoney` | (勢力) | 領地数・戦力・収入・資金 | △（`faction_money` のみ） |
| `inPower` | (勢力, 領地\|ユニット…) | 全部持っているか | ○（`base_owner`・`person_faction`） |
| `inSpot` / `inRoamSpot` | (領地, ユニット…) | その領地にいるか | ○（`person_base`） |

## 13. 条件式の関数（戦闘中）[C][D]

| 関数 | 引数 | 返す値 | Ex |
|---|---|---|---|
| `inBattle` | (ユニット\|勢力…) | 全員この戦闘にいるか | ○（`battle_person_state != "absent"`） |
| `isSameArmy` | (A, B) | 同じ陣営か | × |
| `isNowSpot` | (領地) | この領地の戦いか | × |
| `getTime` | () | 戦闘の時計 | ○（`battle_seconds`・`battle_tick`） |
| `getLimit` | () | 残り時間 | × |
| `isInterval` | (数値) | 一定間隔ごとに 1 | △（`battle_tick() % n` で作れるが開始条件は一度きり） |
| `getLife` | (ユニット) | 残り体力（%） | △（技の Lua だけ `caster_hp` など） |
| `isActive` | (ユニット) | 動いているか | × |
| `isDead` / `isAnyDead` | (ユニット…) | 全員／誰か倒れたか | ○（`battle_person_state == "defeated"`） |
| `isAllDead` / `isRedAlive` / `isBlueAlive` | (ユニット) / () | 陣営が全滅したか | △（勝敗の判定は自動） |
| `getRedCount` / `getBlueCount` | () | 陣営の生き残り数 | △（区域内なら `units_in_area`） |
| `countUnit` | (ユニット) | その兵の生存数 | × |
| `countSkill` | (技) | 飛んでいる技の数 | × |
| `countPost` | (陣営, ユニット, 四角) | 四角の中の数 | ○（`units_in_area`・`unit_count`） |
| `getDistance` | (A, B \| x, y) | 距離 | × |
| `isPostIn` | (陣営, ユニット\|x,y, 半径) / (陣営, 四角) | 範囲に誰かいるか | ○（`units_in_area`・`battle_person_in_area`） |
| `isDungeon` / `getClearFloor` | (…) | ダンジョン関係 | × |
| `isWhoDead` / `getLifePer` / `isGameOver` / `eqVar` / `inVar` / `amount` / `conVar` / `isSelect` | (不明) | wiki でも詳細不明 | — |

## 14. 変数の計算 [E]

| 関数 | 引数 | 説明 | Ex |
|---|---|---|---|
| `set` / `add` / `sub` / `mul` / `div` / `mod` / `per` | (数値変数, 数値) | 代入・足す・引く・掛ける・割る・余り・百分率 | ○（Lua の計算＋`set_chapter_value`） |
| `setv` / `addv` / `subv` / `clear` / `shuffle` | (@変数, 要素) | 文字変数の入れ・足し・引き・空にする・混ぜる | ○（Lua の表。保存は `set_chapter_value`） |
| `addstr` | (@変数, 文字列) | 文字をつなげる | ○（Lua の `..`） |
| `index` | (@A, 番号, @B) | n番目を取り出す | ○（Lua の表） |
| `gread` / `gwrite` | (名前, 変数[, 文字]) | 全プレイ共通の値を読む／書く | △（地形 Lua の `save_value`・`load_value`） |
| `setud` / `storeud` | (名前, 文字列) | セーブに残る文字の値 | ○（`set_chapter_value`・`chapter_value`） |

## 15. 値を取り出す（push／store）[E]

push は数値変数へ、store は文字変数へ入れる。Ex では「読む関数」がそのまま値を返す。

| 関数 | 引数 | 取り出すもの | Ex |
|---|---|---|---|
| `pushv` | (@変数[, 文字], 数値変数) | 要素の数 | ○（Lua の `#`） |
| `pushRand` / `pushRand2` | (数値変数) | 乱数 | △（地形 Lua のみ） |
| `pushTurn` / `pushCountPower` | (数値変数) | ターン・勢力数 | △（`year`・`month`） |
| `pushForce` | (勢力\|ユニット, 変数) | 戦力 | × |
| `pushDiplo` | (A, B, 変数) | 友好度 | × |
| `pushSpot` | (勢力, 変数) | 領地数 | × |
| `pushBaseLevel` / `pushTrain` / `pushTrainUp` | (勢力, 変数) | 底上げ・訓練 | × |
| `pushGain` / `pushCastle` / `pushCapa` | (領地, 変数) | 経済・城壁・駐留数 | ○（`base_income`・`base_fortification`・`garrison_capacity`） |
| `pushCon` | (領地, 種類, 変数) | その領地の兵の数 | △（`garrison_count` は部隊数） |
| `pushSpotPos` | (領地, x, y) | 地図上の位置 | × |
| `pushLevel` / `pushMoney` / `pushMerits` / `pushTrust` | (ユニット, 変数) | レベル・所持金・戦功・信用 | ○（`person_level`・`person_money`・`person_merits`・`person_trust`） |
| `pushLoyal` / `pushSex` / `pushRank` | (ユニット, 変数) | 忠誠・性別・身分 | × |
| `pushStatus` | (ユニット, 能力, 変数) | 能力値 | △（補正分だけ `person_battle_bonus`） |
| `pushItem` | (アイテム, 変数) | 持っている数 | × |
| `pushBattleHome` / `pushBattleRect` / `pushLimit` | (変数…) | 戦場の守り位置・広さ・残り時間 | × |
| `storePlayerUnit` / `storePlayerPower` | (@変数) | プレイヤー本人・勢力 | △（`faction_id()`） |
| `storeAllPower` / `storeComPower` / `storeNowPower` | (@変数) | 勢力の一覧 | × |
| `storeAllSpot` / `storeNeutralSpot` / `storeNextSpot` | (…, @変数) | 領地の一覧・中立・隣 | × |
| `storeAllTalent` / `storeTalentPower` | (…, @変数) | 人材の一覧・旗揚げ勢力 | × |
| `storePowerOfForce` | (順位, @変数) | 戦力が n 番目の勢力 | × |
| `storePowerOfSpot` / `storePowerOfUnit` | (領地\|ユニット, @変数) | 持ち主の勢力 | ○（`base_owner`・`person_faction`） |
| `storeSpotOfPower` / `storeSpotOfUnit` | (勢力\|ユニット, @変数) | 領地 | △（`person_base` のみ） |
| `storeLeaderOfPower` / `storeLeaderOfSpot` / `storeRoamUnitOfSpot` / `storeUnitOfPower` / `storeUnitOfSpot` / `storeMemberOfUnit` / `storeMasterOfPower` | (…, @変数) | 隊長・人材・部下・主の一覧 | × |
| `storeBattleSpot` / `storeAttackPower` / `storeDefensePower` / `clearBattleRecord` | (@変数) | 直前の戦いの場所・攻め手・守り手 | △（`battle_result`・`battle_timed_out`・`battle_withdrew`） |
| `storeAliveUnit` / `storeTodoUnit` / `storeRectUnit` | (…, @変数) | 戦場のユニット一覧 | × |
| `storeSkillOfUnit` / `storeClassOfUnit` / `storeBaseClassOfUnit` / `storeRaceOfUnit` / `storeSkillset` | (ユニット, @変数) | 技・クラス・種族 | △（`person_unit`・`person_battle_skill`） |

---

## 16. 経験値・技の話（#1362 に向けたメモ）

- **VT には経験値をスクリプトで計算する関数がない。** スクリプトから触れるのは `addLevel` `setLevel` `addStatus` `setStatus` `pushLevel` `pushStatus` と、技の `addSkill` `eraseSkill` `changeClass` だけ。経験値の増え方や上がる能力は、データ（unit・class 構造体や context 構造体）の設定で決まる。
- **VT の技もスクリプトを持たない。** 技は skill 構造体の項目（`func = missile/sword/heal/summon/charge/status`、`next` `next2` `next_last` `next_interval` で次の技へつなぐ など）で組み立てる。[H]
- つまり Ex の「技の Lua（発動条件・命中時・周期）」と「経験値の Lua」は **VT より一歩進んだ部分** で、VT の関数をまねる必要はない。参考になるのは「何を読めて何を変えられるか」の範囲。
- VT にあって Ex にまだないもので、経験値・技に近いものは次のとおり。
  - 戦闘中に技を足す・消す（`addSkill` `removeSkill` の戦闘版）
  - レベルを足す（`addLevel`）、能力値をそのまま読む（`pushStatus`）
  - 距離（`getDistance`）、残り体力（`getLife`）を戦闘のどこでも読む
  - 乱数（`rand`）を戦略と技の Lua でも使う

## 17. Ex にないもののまとめ（多い順の分野）

1. **一覧を取り出す関数**（store 系）：勢力・領地・人材を「全部」集めて回す仕組みがない。Lua で表を返す関数を足すと、まとめて処理できる。
2. **戦闘中の細かい部隊命令**：まっすぐ移動、ずらす、隊形、速さ、操作しない部隊の時計を戻す など。
3. **戦闘中の計測**：距離、残り時間、陣営の生存数、飛んでいる技の数、一定間隔での繰り返し（`rif`）。
4. **勢力の見た目と CPU の方針**：旗・名前の変更、攻める先、友好度、共通の敵、訓練と底上げ。
5. **人材の状態**：消す（死亡）、行動済み、忠誠・性別・身分、種族変更、部下にできる種類。
6. **画面まわり**：地図の印（`spotmark`）、ユニット追従カメラ、題字、タイトルへ戻る、クリア後の閲覧モード。
7. **ないままでよいもの**：ダンジョン、内政ユニット、アイテムの店、旧版の名残（`worldSkin` `ppl1` `setWorldMusic` など）。Ex の設計に無い仕組みのため。

どれを足すかは設計に関わるので、足すときは対象の Issue で作者に相談する。
