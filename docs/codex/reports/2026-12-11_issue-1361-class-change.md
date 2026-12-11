# 成長③：戦果の画面での転職（#1361）

仕様書：`docs/codex/tasks/BATTLE-GROWTH-EXP.md`（§1.1 change・§1.2 troop_ranks・§5 段階3）。基準 `prototypes-02-09` 5f7c91f（成長①②④の取り込み後）、ブランチ `claude/project-thread-3c1jb4`。作者の決定（2026-12-11）に従う。

## できたこと
作品に `growth` の表があるときだけ動きます。無い作品・転職した兵がいない人材は今までと同じです（照合値の試験で確認）。

- **兵の兵種（troop_ranks の4つ目）**（`scripts/growth.gd`）：`[Lv, 経験値, {伸ばした分}, "兵種ID"]`。検査（文字列か）、正規化（存在しない兵種・人材の troop と同じ兵種は4つ目を外す。Lv の上限はその兵の兵種で丸める）、`rank_troop`・`with_rank_troop`・`change_targets`・`auto_change_unit`（転職が輪になっても止まる）。作品の検査（scenario_authoring）と保存の読込（core.from_dict）は同じ `ranks_problem` を使う。
- **出撃**（`strategy_battle.gd` の `troop_rows`）：兵の並びを保ったまま、続けて同じ兵種の兵を1つの塊にして `squad.troops` に渡す。転職した兵がいる部隊だけ `squad._base_troop`（人材の troop）を付け、戦果で4つ目を付け直す（`battle_growth.person_result`）。強さの見積もり（`person_power`）は兵種ごとに足す。
- **戦果**（`core.apply_battle` の最後）：兵の自動転職（`auto_change_troops`、ログ「○○の槍兵2人が騎兵になった」）と、プレイヤー以外の勢力の隊長の自動転職（先頭）。戦果の画面に出すため `res.troop_changes`・`res.class_changes` を書く。実戦・簡易戦闘のどちらも同じ。
- **隊長の転職**：`class_change_options(pid)`（今のレベルと今の兵種の change から求める）、`change_person_class(pid, unit)`（`person.leader` だけを替える）。
- **戦果の画面**（`strategy_main.gd` の `_add_class_change_rows`）：兵の転職・CPU の転職の行、プレイヤーの隊長には「○○は転職できます：剣士→騎士／槍騎士」と「転職する」（転職先が複数なら「騎士に転職」など）・「しない」。選ばずに閉じたら「しない」と同じ。

## 試験
| 試験 | 成功 | 失敗 |
|---|---:|---:|
| `check_growth_class_change`（4つ目の検査・正規化・古い保存・存在しない兵種、自動転職と輪、補充・減少・兵種の入れ替え、強さの見積もり、保存の往復、混成の出撃で兵種と能力、戦闘後の並びと兵種、戦果での自動転職、CPU の隊長、転職後の能力＝新兵種＋レベル分＋伸ばした分） | 29 | 0 |
| `editor_growth_class_change_result`（戦果の画面のボタンを実際のマウス入力で押す：転職先・しない・次の戦果でまた聞く・閉じる） | 9 | 0 |
| 関係する check_*（52本、新しい試験を含む）と editor_*（4本） | 53本成功 | 3本失敗 |

- 失敗3本：`check_authored_city_bridge`（2件）と `check_returning_tide_portable_f5` は変更前（5f7c91f）でも同じ失敗。`check_reveal` は画面なしでの描画の試験で、この環境では絵が取れず時間切れ（今回の変更と無関係）。
- 照合値：check_strategy 9d4e0516a15f36f1、check_determinism cb28a9fe94cc8b20（run_tests.ps1 と同じ）。C++ の変更はありません。

## 判断したこと
- 存在しない兵種の4つ目は、保存の読込でも作品の検査でも誤りにしない（読むときに外す）。文字列でないものだけ誤り。
- 兵の自動転職は、転職先でさらに条件に届けば同じ戦果で続けて転職する。隊長（CPU）は1回の戦果で1段だけ。
- 戦闘中には兵種を替えない（戦闘中は「転職できる」印だけ、成長②のまま）。

## 残り
- 戦闘画面の結果表示（戦闘の場面の終わりの画面）には転職を出していない。戦略へ戻った戦果の画面だけ。
- ステージ制（戦略を通らない戦闘）での転職は対象外。
