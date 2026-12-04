# #650　鈴の渡し場の技の稽古

作者画面から開いて遊べる稽古作品を追加した。作品の設定と同梱の地図を一緒に置き、既存の兵種チップと戦略地図の素材を使う。技は人材に割当済み。 [作品のJSON](../../../prototypes/09_strategy/data/strategy/b04_skill_sample/scenario.json) [同梱の地図](../../../prototypes/09_strategy/data/strategy/b04_skill_sample/assets/yard.json)

| 人材と技 | 下見 | 通常戦闘（種650、30刻み/秒） |
| --- | --- | --- |
| ミオ「渡し守の手当て」 | 傷ついた味方だけが18回復。発動条件のLuaは体力不足5で待ち、不足11で許可 | 22、58、94、130、166刻みに計5回。傷ついたスズとミオ本人を対象にし、敵への回復は0回。決着後は回復しない |
| スズ「水の印」 | 命中ダメージが1以上のときだけ鈍足「ぬれた足取り」を要求 | 追尾弾1発が59刻みに命中し、敵だけに鈍足を付けた。95刻みに自然に切れ、再付与なし |
| ナギ「鈴の三連射」 | 0.2秒、0.4秒、0.6秒で発射し、0.9秒で硬直終了 | 49刻みに溜めを開始し、そこから6、12、18刻みに発射。同じ相手に65、71、77刻みで命中し、最後の発射から9刻みで硬直が終わった |

作者用の読み込み、通常の戦略出撃から `ActiveBattleSave.make_sim` を通る戦闘計算、技の下見ロジックとLuaの評価をWindows版Godot 4.7.2で実行し、26件成功・0件失敗。既存の回復11件、命中Lua39件、連射16件もすべて成功。自動試験はヘッドレスで行った。ボタン操作と描画は手順として記載した。

## 付与済みの強化を解除する場合

命中時のLuaが使える操作は `apply_status(effect_id)` による状態付与。発動条件のLuaは体力と戦闘の刻みを読み、真偽値を返す。周期Luaには回復・ダメージ・状態付与がある。効果IDを指して付与済みの状態を消す操作は、これら3つの環境に公開されていない。 [命中時のLua](../../../prototypes/09_strategy/scripts/skill_hit_lua.gd#L13) [発動条件のLua](../../../prototypes/09_strategy/scripts/skill_cast_lua.gd#L13) [周期Lua](../../../prototypes/09_strategy/scripts/effect_period_lua.gd#L13)

同じ作品に強化「息を整える」（`b04_guard`）を定義した。専用試験の `_dispel_gap` が戦闘開始時に稽古相手へこれを付け、複製した「水の印」の命中Luaで `remove_status("b04_guard")` を試す。下見と通常戦闘ともに関数が未定義と報告した。59刻みの命中後も31刻みぶん強化が残り、90刻みに自然終了した。解除の試行は専用試験の複製に限り、配布用の技は通常の鈍足を使う。 [再現試験](../../../prototypes/09_strategy/tests/check_b04_skill_sample.gd)

残る用途は「実際に命中した対象から、指定した強化だけを即時解除する」。指定した状態を持たない場合と、他の状態が同時に付いている場合も確認が必要。

## 開き方と再現

1. 戦略マップの制作画面で「戦略シナリオを開く」から `scenario.json` を選ぶ。地図の `assets/yard.json` はそのまま一緒に置く。
2. 「技を作る…」で「渡し守の手当て」「水の印」「鈴の三連射」を選ぶと、設定と下見を確認できる。
3. 「試遊」で「渡し守」を選び、「稽古小屋」から「鈴の渡し場」に出撃する。回復を見るときはスズとミオ、鈍足はスズ、三連射はナギを選ぶ。通常戦闘を選び、必要なら戦闘画面で青のCPUを有効にする。

```powershell
godot --headless --path prototypes/09_strategy --script res://tests/check_b04_skill_sample.gd
```

起点 `b7f1a5dccd12d6ec93de42196afdb1e4089b2e58`。枝 `codex/b04-completion`。 [#650の担当範囲](https://github.com/ButaMonky/vahren-extension/issues/650#issuecomment-7403230346)

```scope
allow: prototypes/09_strategy/data/strategy/b04_skill_sample/**
allow: prototypes/09_strategy/tests/check_b04_skill_sample.gd
allow: docs/codex/reports/2026-12-04_issue-650-skill-sample.md
```
