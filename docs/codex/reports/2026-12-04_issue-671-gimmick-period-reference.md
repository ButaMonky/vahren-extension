# #671 ギミックと周期効果の入力欄からLuaの用例を開く

| 場所 | 確認したこと |
|---|---|
| ギミック → 発生条件（Lua） | 開始条件で絞った一覧を開き、人数判定の例を挿入。条件を適用するまで保存データはそのまま。 |
| 効果を作る → 周期のLua | 周期効果で絞った一覧を開き、回復の例を挿入。保存前に「試す」で体力の変化を確認。 |

一覧に、発生条件で使う人数判定・足場の人数・経過秒と、周期効果で使うダメージ・状態付与の例を追加した。戦闘の計算やLuaの公開APIは従来どおり。

![周期Luaの入力欄と下見](images/lua-reference-period-preview.png)

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 地図のイベント一覧 | 16 | 0 |
| 周期Luaの条件付き状態 | 24 | 0 |
| Lua関数一覧 | 22 | 0 |
| 周期Luaの条件付き状態・Windows Radeon OpenGL 1920×1080 | 26 | 0 |

周期Luaの描画試験はウィンドウ上のボタン座標にクリックを送って確認。ギミックの挿入は画面なしでボタンの信号から確認。周期Luaの警告は、意図的に無効な効果IDや数値を入れる既存の試験に対応する。

手で確かめる場合は、ギミックの「発生条件（Lua）」か効果の「周期のLua」で「Lua関数一覧…」を押し、使いたい例の「例を挿入」を選ぶ。その後、「条件を適用」または「試す」を押す。

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-671-gimmick-period-reference.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/lua-reference-period-preview.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/gimmick_event_list.gd（許可：prototypes/09_strategy/scripts/editor/gimmick_event_list.gd）
OK  prototypes/09_strategy/scripts/strategy/lua_author_reference.gd（許可：prototypes/09_strategy/scripts/strategy/lua_author_reference.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_effect_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_effect_editor.gd）
OK  prototypes/09_strategy/tests/check_effect_period_lua_status.gd（許可：prototypes/09_strategy/tests/check_effect_period_lua_status.gd）
OK  prototypes/09_strategy/tests/editor_gimmick_events.gd（許可：prototypes/09_strategy/tests/editor_gimmick_events.gd）
結果：OK 7 件、NG 0 件
```
