# 戦略イベントのLuaから拠点・人材・時期を読む

起点は 7cf9463eebf1445476888b4e1bd9406410dce278、作業枝は codex/scenario-lua-strategy-facts です。

## まとめ

戦略イベントのLuaで base_owner(id)、person_base(id)、year()、month()、season_id() を使えます。「関数と用例」にも追加しました。存在しない拠点や人材のIDは nil を返し、存在しているが持ち主や所在地が空の場合と区別できます。

本番では条件を評価する時点で拠点・人材・年月・季節を参照します。条件に読み取った世界の状態は、途中セーブの場面に複製しません。既存のLua文字列と場面の保存形式を使います。作者画面の下見には、作品の開始時の値を使います。

## 確認

自作の地図を使う小さな章に「砦が青の所属で、イサが砦にいる」という条件を置きました。ゲームを開始して、戦闘前の進行は「砦は敵の手にある」を選びます。出撃前に通常の枠へ保存し、読み戻した作品で通常の自動戦闘を最後まで回しました。勝利結果を通常の処理で反映して砦と人材の状態を更新しました。その後の戦略セーブを通常の読み込み口で開くと、再開した同じ条件が「砦を確保」へ進みます。

![戦略状態を読むLuaを1920×1080の作者画面で下見](images/2026-12-04_scenario-lua-world.png)

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 新しい関数の導入前 | 0 | 4 |
| 専用試験・ヘッドレス | 14 | 0 |
| 専用試験・Windows 1920×1080 | 15 | 0 |
| 既存のLua入力・分岐・章・戦闘までの経路 | 78 | 0 |
| check_strategy | 一致 | 0 |

check_strategy は dcedb91280542acf。戦闘計算と地図の読み書きの変更はありません。

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-546-scenario-lua-world.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_scenario-lua-world.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/scenario_event.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_main.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_main.gd）
OK  prototypes/09_strategy/tests/check_scenario_lua_world.gd（許可：prototypes/09_strategy/tests/check_scenario_lua_world.gd）
結果：OK 6 件、NG 0 件
```
