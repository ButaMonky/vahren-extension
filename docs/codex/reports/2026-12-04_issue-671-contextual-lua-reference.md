# #671 Lua入力欄から用例を挿入

技の発動・命中、地形の戦闘開始、章の条件・変更の各入力欄に「Lua関数一覧…」を追加した。開いた欄に合う関数が先に表示される。「例を挿入」は同じ場面の例をカーソル位置か選択範囲に入れる。ほかの場面へ切り替えて説明を読むこともできる。命中時の一覧に `remove_status(effect_id)` の例を追加した。

![技の命中Luaの関数一覧](images/lua-reference-contextual-insertion.png)

| 確認 | 成功 | 失敗 |
|---|---:|---:|
| Lua関数一覧・Windows Radeon OpenGL 1920×1080 | 23 | 0 |

技の命中Luaで、初期絞り込み、別場面と空の検索結果での挿入無効化、選択範囲の置換、保存前の技データ、1回の元に戻すを確認した。初回は試験用の技画面にシナリオデータを渡さずにエラーが出たため、既存の制作見本を渡して描画環境で確認した。数値照合の対象になるネイティブコードや地図の読み書きに差分はない。

手で確かめるときは、技の編集で「命中時のLua」を開き、入力欄の一部を選んで「Lua関数一覧…」から「例を挿入」を押す。元に戻すと、挿入前の本文に戻る。

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-671-contextual-lua-reference.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/lua-reference-contextual-insertion.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/terrain_maker_form.gd（許可：prototypes/09_strategy/scripts/editor/terrain_maker_form.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/lua_author_reference.gd（許可：prototypes/09_strategy/scripts/strategy/lua_author_reference.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd）
OK  prototypes/09_strategy/tests/editor_lua_author_reference.gd（許可：prototypes/09_strategy/tests/editor_lua_author_reference.gd）
結果：OK 7 件、NG 0 件
```
