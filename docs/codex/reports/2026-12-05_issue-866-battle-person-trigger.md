# 作業報告　戦闘中の人材を指定してギミックを始める

Issue #866。開始点 `62cef2ec1cc3e07d390f4b6cefd6eb66e8e22c5d`。枝 `codex/battle-person-condition`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`。

## まとめ

ギミックの「発生条件（Lua）」で、作品の人材の「ID」欄に表示される値を指定できる。通常戦闘と、作品の人材を選んだ試験戦闘で同じ判定を使う。発生条件内で `battle_person_state(id)` を呼ぶと、生存は `alive`、戦闘不能は `defeated`、その戦闘に配置されていなければ `absent` が返る。例えば次のコードで、隊長が倒れた後の刻みに台本が一度だけ始まる。

```lua
return battle_person_state('captain') == 'defeated'
```

- 独立した台本の発生条件として保存する。下見はいつでもその台本の0秒から再生できる。
- 部隊で指揮役が変わっても、発生条件では当初の人材を追う。試験戦闘で同じ人材IDを複数の部隊に選んだ場合は、生存している配置が一つでもある間は `alive` とする。
- 戦闘の進行を止めて会話することと、会話後の変身は後続の作業。

![ギミックの作者画面で人材判定の例を挿入する](images/2026-12-05_issue-866-battle-person-trigger.png)

## 確認

1920×1080の画面で、関数一覧を開いて用例を挿入し、指定IDを変えた条件を地図に保存した。読み直した地図を使って実際の戦闘計算で隊長を倒した。戦闘不能直後のセーブを新しい計算に復元し、元の戦闘と再開した戦闘で、配下の昇格と台本の開始が同じ刻みに一度だけ起きることを確認した。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 専用試験、ヘッドレス | 12 | 0 |
| 専用試験、Windows・1920×1080、画面記録込み | 13 | 0 |
| 台本の開始条件 | 11 | 0 |
| 地図のイベント一覧 | 16 | 0 |
| 戦闘の途中復元 | 26 | 0 |
| 作品の隊長を選ぶ試験戦闘 | 13＋子プロセス7 | 0 |

戦略の照合値 `dcedb91280542acf` が一致。C++と `battle_map.gd` の変更はなく、全試験と照合値7本の一括実行は行っていない。既存の `editor_gimmick_events.gd` では、発生条件の用例が1件増えたため、画面に出る件数の期待値を5件から6件に変更した。

## 範囲検査

```text
OK  docs/codex/reports/2026-12-05_issue-866-battle-person-trigger.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-05_issue-866-battle-person-trigger.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/data_loader.gd（許可：prototypes/09_strategy/scripts/data_loader.gd）
OK  prototypes/09_strategy/scripts/gimmick_runner.gd（許可：prototypes/09_strategy/scripts/gimmick_runner.gd）
OK  prototypes/09_strategy/scripts/gimmick_trigger.gd（許可：prototypes/09_strategy/scripts/gimmick_trigger.gd）
OK  prototypes/09_strategy/scripts/strategy/lua_author_reference.gd（許可：prototypes/09_strategy/scripts/strategy/lua_author_reference.gd）
OK  prototypes/09_strategy/tests/check_battle_person_trigger.gd（許可：prototypes/09_strategy/tests/check_battle_person_trigger.gd）
OK  prototypes/09_strategy/tests/editor_gimmick_events.gd（許可：prototypes/09_strategy/tests/editor_gimmick_events.gd）
結果：OK 9 件、NG 0 件
```
