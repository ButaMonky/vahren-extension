# #1791 戦略画面の戦果の窓で相打ちを見分ける（報告）

担当：Claude Duet　ブランチ：`claude-duet/1791-strategy-mutual`（起点 `origin/prototypes-02-09` = 69368d36）

## 何が困っていたか
両軍が同じ刻みに全滅した（相打ち）戦闘は、作者の決定（#1311）どおり「時間切れ＝守り側の勝ち」（勝敗の値 2）として扱われる。
戦闘画面の文言は #1787（PR #1789）で「相打ち」にしたが、戦略へ返す戦闘結果に相打ちの印が無く、
戦略画面の戦果の窓は「時間切れ　攻め側は引き上げ」と出ていた。

## 変えたこと
| ファイル | 内容 |
|---|---|
| `scripts/battle_time.gd` | 相打ちの決まり `is_mutual_destruction(winner, alive_blue, alive_red)` をここへ1か所だけ置いた。 |
| `scripts/main.gd` | 同名の static 関数は `BattleTime` の決まりを呼ぶだけにした（文言・動きは同じ）。 |
| `scripts/strategy/strategy_battle.gd` | `collect`：時間切れの結果で相打ちなら `mutual: true` を書く（相打ちのときだけ）。`winner`・`timeout` はそのまま。おまかせ戦闘（`run_auto`）も `collect` を通るので同じく付く。 |
| `scripts/strategy/strategy_main.gd` | 戦果の窓：相打ちなら見出しを「相打ち　攻め側は拠点を取れず」（守り側の立場では「相打ち　防衛成功」）、説明を「両軍が同時に全滅しました。守り側の勝ちとなり、攻め側は拠点を取れません。」にした。時間切れ・勝ち・負けの文言は変えていない。 |
| `scripts/strategy/core.gd` | `apply_battle` の記録（ログ）の1行：相打ちなら「○○ は △△ で守り側と相打ちになり、拠点を取れなかった」。扱い（拠点・兵・経験）は時間切れと同じ。 |
| `tests/check_issue_1791_strategy_mutual.gd` | 新しい試験（画面なし）。 |

## 決めたこと（判断）
- **決まりの置き場所**：指示は「main.gd の static 関数を使い回す」。ただし `main.gd` は自動読込（Bridge など）を使うため `strategy_battle.gd` から preload すると読めず、さらに `main.gd` が `strategy_battle.gd` を preload しているので読み込みが輪になる。そこで決まりを両方が既に読んでいる `battle_time.gd`（時間切れの値 2 を持つ所）へ移し、`main.gd` の関数はそれを呼ぶだけにした。決まりは1か所のまま。
- **印の書き方**：`mutual` は相打ちのときだけ書く。無ければ相打ちではない（既定値 false）。
- **保存**：戦闘結果（`Bridge.battle_result`）は保存されない受け渡し用の値で、戦闘中の保存から再開した場合も `collect` が戦闘の状態から作り直すため、保存の形は変えていない（版も上げていない）。`last_battle_facts`（物語の分岐用）にも足していない。物語の分岐は今までどおり「時間切れ」の枝を通る。
- **CPU 同士の簡易戦闘（`core.quick_battle`）**：時間切れも相打ちも起きない作りなので変更なし。
- **記録の文言**：戦果の窓と同じく、ログの1行も相打ちと分かる文言にした（扱いは同じ）。

## 試験
新しい試験 `check_issue_1791_strategy_mutual.gd`：**28 成功 / 0 失敗**
- 戦闘画面と同じ決まりで相打ちを判定する。
- 両軍を同じ刻みで倒すと、結果に `mutual` が付き、`winner: defend`・`timeout: true` は今までどおり。戦闘画面の「戦略へ戻る」で渡す結果にも付く。
- 戦略画面の戦果の窓が相打ちの文言（攻め側・守り側の両方の立場）で、「時間切れ」と出ない。
- 同じ結果から印だけ外したもの（ふつうの時間切れ）と比べ、記録を除く戦略の状態が完全に同じ。違うのはログの1行だけ。
- 両軍が残った本当の時間切れは印が付かず、窓・ログとも今までの文言。

回帰試験（すべて今回の作業コピーで実行）
| 試験 | 結果 |
|---|---|
| check_strategy | hash=9d4e0516a15f36f1（変化なし） |
| check_determinism | CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20（変化なし） |
| check_issue_1787_battle_view_smalls | 28 / 0 |
| check_save_additive | 7 / 0 |
| check_campaign_survivors_growth | 17 / 0 |
| check_returning_tide_field_timeout | 36 / 0 |
| check_issue_1121_timeout_resume | 100 / 0 |
| check_issue_1115_same_tick_timeout_resume | 89 / 0 |
| check_issue_1121_siege_outcomes_resume | 532 / 0 |
| check_returning_tide_siege_endings | 171 / 0 |
| check_returning_tide_defeat_withdraw | 52 / 0 |
| check_city_campaign | 31 / 0 |
| check_battle_awakening_scene | 14 / 0 |
| editor_growth_class_change_result（xvfb） | 9 / 0 |
| editor_battle_signal_return（xvfb） | 15 / 0 |
| check_authored_scenario_roundtrip | 26 / 1（「召喚する兵種を弓兵にする」。起点 69368d36 でも同じ失敗＝以前からのもの） |

C++（native/）・SConstruct・third_party・照合値は触っていない。

## 残り
- おまかせ戦闘で実際に相打ちが起きる場面は作れなかったため、`run_auto` は「`collect` を通る」ことの確認のみ（同じ関数なので印は付く）。
