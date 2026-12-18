# #2438 戦闘の AI を Lua の台本で上乗せする（段階1）報告

## 目的
後から色々な戦術・AI を「ファイルを足すだけ」で増やせるよう、軍（陣営）ごとに Lua の台本を1つ持たせる口を作った。台本は組み込みの作戦（battle_army_tactics.cpp）への上乗せで、何も書かなければ今までと同じ戦い。

## 作ったもの
- `prototypes/09_strategy/scripts/battle_ai_script.gd`：台本の係。入口 `on_start`・`ai.every(秒, 関数)`・`on_unit_down`・`on_arrive`・`on_move_timeout`・`on_resume`、覚え書き `ai.memo`。
- 部品：部隊を場所へ／味方の所へ動かす（`ai.move`・`ai.move_to_unit`、着いたら or 持ち時間切れで組み込みの作戦に戻る）、部隊・隊長・部下・人材・兵種・移動力・難易度・人の操作側かの読み取り、`ai.rand`。技の Lua の部品（技の付け外し・状態・select_units・残り時間など）も使える。
- `battle_core.cpp` の `order_move`：軍の作戦の進み方で枠へ歩いている兵の道を捨てる（そうしないと新しい行き先に付いて行かない）。
- 仕様書 `docs/codex/tasks/BATTLE-AI-SCRIPT.md`、地図 `docs/battle-code-map.md`、情報の一覧 `LUA-INFO-CATALOG.md` に1行。

## おすすめで決めた点
- 上乗せ（置き換えではない）。台本の誤りでは戦闘を止めず、知らせて組み込みの作戦で続ける。
- 軍ごとに Lua を分ける（敵味方で覚え書きを見られない）。出来事の時だけ呼ぶ（重くしない）。
- 途中保存は「on_start をやり直し＋覚え書きを戻す」（台本側に保存用の書き方を要らなくする）。保存の版は上げない。
- 移動の持ち時間の既定 =（直線距離 ÷ 部隊で一番遅い人の速さ）× 3 + 5秒。時間切れは別の入口 `on_move_timeout`（「着いたら次へ」の台本が誤って進まないように）。

## 確かめたこと
- check_battle_ai_script 64/0、check_battle_checkpoint 26/0、check_battle_hooks 110/0、check_issue_2243_classic_summon_flash 17/0（本線取り込み後）。
- 段階1の実装時：GDScript 回帰 62本中59本合格（残り3本は基準でも失敗／試験名の誤り）、core_tests 成功14・失敗1（classic_battle_test の召喚1件、基準でも失敗）。
- 独立レビュー：1回目「要修正（軽め）」→ restore の二重登録・着かない部隊の縛り・試験の抜け・memo 上限の単位を直した。

## 残り
- 段階2（作者決定 2026-12-18）：AI ファイルを勢力ごとの設定欄で選び、戦闘（ステージ）の設定で上書き。空欄なら組み込みの作戦だけ。
- 段階3：例の台本（作者 PC 側、原作固有の ID は公開リポジトリに入れない）。
- Windows 実機での起動確認。
