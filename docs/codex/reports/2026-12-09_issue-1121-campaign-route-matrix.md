# #1121「返し潮の灯台」勢力別の結末経路

対象：`prototypes-02-09` の `52a4fd6061b4d5252847fdb45399d0a10ea1a987`、作業枝 `codex/campaign-route-matrix-review`、Dot専用作業コピー `campaign-routes`。基準作品：`prototypes/09_strategy/data/strategy/returning_tide_campaign.json`。この表は作品定義から導いた経路で、実プレイの成立は別判定。

## 1. 通常入口で扱う勢力と経路

西は汐杭の舟組（`boat_union`）、東は岬守の烽火隊（`beacon_watch`）。両者は作品の `intro_events` に登録され、通常タイトルの既存試験 `editor_returning_tide_title.gd` も対象にする。生データの `player: true` は西にのみあり、この印の個数を勢力選択数とみなさない。潮見の番衆（`shore_watch`）と潮門衆（`sill_order`）は中立で、受入対象の開始勢力ではない。

| 勢力・段階 | 出撃ノード／拠点 | 勝利かつ占領 | 敗北／撤退／時間切れの終端 | 勝利時の占領不一致の終端 |
| --- | --- | --- | --- | --- |
| 西・野戦 `w_field` | `w_field_sortie`／`west_reed` | `w_field_won → w_field_win_result → w_works` | `w_field_loss_end`／`w_field_retreat_end`／`w_field_timeout_end` | `w_field_ownership_mismatch` |
| 東・野戦 `e_field` | `e_field_sortie`／`east_flat` | `e_field_won → e_field_win_result → e_works` | `e_field_loss_end`／`e_field_retreat_end`／`e_field_timeout_end` | `e_field_ownership_mismatch` |
| 西・攻城 `w_siege` | `w_siege_sortie`／`tide_keep` | `w_siege_won → w_siege_win_result → w_end_open` 内の `final_words → ending` | `w_siege_loss_end`／`w_siege_retreat_end`／`w_siege_timeout_end` | `w_siege_ownership_mismatch` |
| 東・攻城 `e_siege` | `e_siege_sortie`／`tide_keep` | `e_siege_won → e_siege_win_result → e_end_three` 内の `final_words → ending` | `e_siege_loss_end`／`e_siege_retreat_end`／`e_siege_timeout_end` | `e_siege_ownership_mismatch` |

出撃先の既定マップ（`prototypes/09_strategy/data/` 基準）は西の野戦 `maps/field_reeds_w.json`、東の野戦 `maps/field_flat_e.json`、両勢力の攻城 `maps/siege_tide_keep.json`。野戦拠点の初期所有は潮見の番衆、城は潮門衆。

非勝利の各分岐は同じ接頭辞の会話ノード（`*_loss`／`*_retreat`／`*_timeout`）から表の終端へ行く。撤退の候補辺は野戦で西 `west_reed–west_quay`、東 `east_flat–east_lodge`、攻城で `tide_keep–west_slip`／`tide_keep–east_slip`。帰還先の実際の許可・選択・反映とは別。

| 勢力 | 意図的な選択（勝利後） | 攻城への準備 |
| --- | --- | --- |
| 西 | `w_works` で `west_quay` を「返し潮の船渠」に改名。`w_pass_choice` の「地図を見直す」は `w_review_pass` 経由で同じ選択へ戻る。「道を開く」は `w_open_pass` で `west_reed–west_slip` を開き `w_ready` へ。 | `w_ready` で移管と灯台城の浮上を演出し、西桟橋 `west_slip` に接続。`w_siege_ready` が成立すれば `w_siege`、不成立なら `w_siege_pending → w_blocked`。 |
| 東 | `e_works` で `east_lodge` を「三灯の詰所」に改名。`e_pass_choice` の「地図を見直す」は `e_review_pass` 経由で同じ選択へ戻る。「道を開く」は `e_open_pass` で `east_flat–east_slip` を開き `e_ready` へ。 | `e_ready` で同様に移管と浮上、東桟橋 `east_slip` に接続。`e_siege_ready` が成立すれば `e_siege`、不成立なら `e_siege_pending → e_blocked`。 |

準備は両勢力とも番衆の長を `haku` に変更、`signal_post` と `ren` を潮門衆へ移管し、浮上後に `razu`・`muro` を城へ配置する。進行条件は `signal_post`・`tide_keep` の潮門衆所有と二人の城への配置。見直しは新しい結末ではない。

## 2. ID照合と試験範囲

静的照合：イベント10、ノード80、次章なしの `end` 20（各勢力で非勝利6、占領不一致2、準備不成立1、勝利結末1）。開始、通常遷移、戦闘結果、条件分岐、選択肢、次章、拠点、開始勢力、道路・撤退辺の非空参照122件は欠落0。イベント内ノードIDの重複0。同じ `watch_takeover`、`final_words`、`ending` は別イベントで使うため、記録時はイベントIDと組にする。この照合は任意Luaの挙動、素材の再配布、現実の到達可能性まで保証しない。

今回の限定実行：Windows / Godot 4.7.2、隔離環境・画面なし。`check_portable_campaign_endings.gd` は成功101・失敗0（終了コード0）。`city_workshop` を基にシナリオ・導入・結末を差し替えた検証作品で、青・赤の勝敗をネイティブ戦闘で確認。無変更の「返し潮の灯台」を遊んだ結果ではない。

同条件で作品そのものを対象にした `check_returning_tide_campaign.gd` は**成功60・失敗2（終了コード1）**。西の `tide_keep` 攻城で攻撃側勝利を期待したが勝利せず、西の結末も出なかった。ログ上は門の破損 tick 418、所有変化イベント tick 474、決着 tick 2858。所有変化の発生だけでは最終勝利を意味しない。二つの失敗は同じ経路で観測されたが、敗因・原因箇所と通常タイトルからの再現性は未確定。よって今回の候補を受入合格にはしない。`check_returning_tide_campaign.gd` の非勝利照合（93–105行）は期待値にも作品定義を使うので、独立した通常プレイの期待値とはしない。

旧 #676 の報告（`2026-12-04_issue-676-remote-all-campaign-results.md` 等）には、作者操作の自動試験534/0、別ホストの画面なし野戦勝利→攻城165/0と野戦非勝利125/0、手元の画面あり自動野戦非勝利126/0がある。当時の試験では時間切れを短縮した野戦用の作品や、途中再開データを変更した攻城条件を含む。これらは今回の本線・無変更の通常作品・手動操作の合格には数えない。

次の手順：通常タイトルで各勢力を選び、野戦前・選択前・攻城前の別セーブを作成。分岐ごとに結果と帰還先を記録し、戦闘中保存→再開と章送りで二重反映を確認する。別環境の起動、旧セーブ、実画面の全分岐、占領不一致・準備不成立の通常到達性は未確認。#1132（保存再開）・#1135（帰還）・#1136（攻城）・#1124（完成根拠）に確認範囲を分ける。製品・試験コードは変更していない。

### 再開時の受入順

1. 通常タイトルから同一作品を選び、西は `west_quay`／`w_field_opening`、東は `east_lodge`／`e_field_opening` を開始時に記録。野戦と攻城は各4結果を別セーブで記録し、時間切れの防衛側勝利と攻撃側の帰還を勝敗分岐とは別に確認する。
2. 作品の検証コピーで次ノード欠落・次章欠落を一つずつ作り、作品検査から該当イベント・欄に移動→修正→保存→再読込→通常入口で再確認する。元の受入作品は変更しない。この作者導線の合否は未確認（#646 #681 #1093 #1095 と変更順を確認）。
### 西側の自動攻城の再実行と既報照合

- 同じ起点で `check_returning_tide_campaign.gd` を再実行し、成功60・失敗2、終了コード1。門破壊418、入城474、決着2858を再現した。
- この並びは閉じた #1076 の既報と一致する。既報では、隊長本人と後任兵を区別する #957 の後、旧4隊から現行3隊へ変わると自動指揮のみでは敗北した。一方、通常の移動・攻撃入力を使う勝利と西の固有結末は #1077 で当時確認済み。今回の自動試験結果を新規の操作不能や結末到達不能とは断定しない。
- 西側攻城の勝利条件を書き換えず、当該版で通常入力経路を通す既存試験と、手動での実画面確認を別に判断する。

### 通常入力と同じ処理を使う攻城の追加試験

同じ起点・Windows Godot 4.7.2 の隔離環境で、既存の `editor_returning_tide_authored_endings.gd` を headless 実行：成功570・失敗0、終了コード0。自動指揮だけでなく西側では門破壊後に通常と同じ移動・攻撃処理へ入力を渡す。西は3398刻み、東は2539刻みで攻撃側勝利し、両勢力の固有結末に進んだ。自動指揮のみを使う別試験の60/2とは条件が違う。人間がマウスで実画面を操作した試験ではなく、全非勝利経路・参照切れからの修復・全保存地点と別物理PCは未確認。受入は継続。
