# 戦略イベントのLua条件を直接書き、行き先を試す

起点は 8ff99549683e959256b490c6c4f36721dfde15fa、作業枝は codex/scenario-lua-condition です。

## まとめ

- 条件は行番号付きのLua欄で直接書きます。「関数と用例」で、勢力、最後の選択、直前の戦闘結果を読む関数の例を挿入できます。
- 下見の勢力、選択肢の値と戦闘結果を指定して「条件を試す」を押すと、成立するかと、そのときの行き先を表示します。構文エラーはLuaの行番号付きで表示します。
- 試す処理は本番と同じ評価関数を使い、作品や実際の進行に書き込みません。条件の文字列と行き先の保存形式は従来どおりです。

## 確認

「峠の検問」に、空文字とエスケープを含むLuaを書いた例を使用。青のときは東門、赤のときは西門へ進みます。画面で条件を試して両方の行き先を確認し、選択値・戦闘結果を変えた場合、構文エラーの2行目、真偽値以外の戻り値も確認しました。作品を保存・再読込してLua文字列と本番評価の行き先を比較しました。

1920×1080のWindowsでは「条件を試す」をビューポートにクリック入力して結果を表示しました。下見用の値を手入力する経路です。

![1920×1080でLuaを試し、成立時の行き先を表示した画面](images/2026-12-04_scenario-lua-condition.png)

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 専用試験・変更前 | 0 | 1（条件を試す入口がない） |
| 専用試験・ヘッドレス | 13 | 0 |
| 専用試験・Windows実画面 | 15 | 0 |
| check_scenario_event | 10 | 0 |
| editor_event_preview_entry | 22 | 0 |
| editor_story_route_inspector | 9 | 0 |
| check_chapter_end_links | 14 | 0 |
| check_authored_scenario_roundtrip | 19 | 0 |

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-534-scenario-lua-condition.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_scenario-lua-condition.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/scenario_event.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd）
OK  prototypes/09_strategy/tests/editor_scenario_lua_condition.gd（許可：prototypes/09_strategy/tests/editor_scenario_lua_condition.gd）
結果：OK 5 件、NG 0 件
```
