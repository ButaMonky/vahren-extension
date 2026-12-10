# 作業報告：勢力の最初の指揮役

- 仕様：Issue #766（親 #758）。担当 Codex。
- 作業枝：`codex/faction-initial-commander`。起点：`65b7e9a`。
- 作業場所：`C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`。

「データ」→「勢力…」で、その勢力に所属する人材を「最初の指揮役」に指定できる。「指定なし」で設定を外す。既存の指定先が見つからないか所属が異なると「要確認」と表示し、選び直すまで保存内容を保持する。保存・再読込後、通常プレイで使われる指揮役名と一致した。

![勢力の最初の指揮役にマレを選んだ状態](images/2026-12-04_issue-766-initial-commander.png)

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 勢力の画面、保存と読み直し | 21 | 0 |
| 同じ確認、Windows 1920×1080、画面記録込み | 22 | 0 |
| 既存の勢力引き継ぎと指揮交代 | 30 | 0 |

変更は勢力編集画面と既存の専用試験。既存の `leader_person` に保存し、物語中のLuaによる指揮交代は従来の処理を使う。戦闘本体と地図の読み書きの変更がないため、照合値7本は対象外。

## 範囲検査

```
OK  docs/codex/reports/2026-12-04_issue-766-initial-commander.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-766-initial-commander.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/scenario_faction_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_faction_editor.gd）
OK  prototypes/09_strategy/tests/editor_faction_fields.gd（許可：prototypes/09_strategy/tests/editor_faction_fields.gd）
結果：OK 4 件、NG 0 件
```
