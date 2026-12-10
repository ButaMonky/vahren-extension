# 作業報告：人材の初期戦略技能

- 仕様：Issue #765（親 #758）。担当 Codex。
- 作業枝：`codex/initial-person-strategy-skills-ui`。起点：`a3f4da3`。
- 作業場所：`C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`。

人材の設定に「初期の戦略技能」を追加した。弓術、統率、獣使いを既存の技能一覧から表示し、選んだ項目を「適用」で保存する。「戦闘の技…」では個々の攻撃や回復の技を従来どおり設定する。保存し直した弓術の持ち主だけが通常プレイで弓兵を雇えることを確かめた。

![人材の初期技能に弓術と統率を選んだ画面](images/2026-12-04_issue-765-person-strategy-skills.png)

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 人材の編集、初期技能、保存と再読込 | 23 | 0 |
| 同じ確認、Windows 1920×1080、画面記録込み | 24 | 0 |
| 人材の複製 | 23 | 0 |
| 人材から戦闘の技への移動 | 15 | 0 |
| 「返し潮の灯台」の人材 | 98 | 0 |

統率を外した場合も、入力済みの初期兵を勝手には減らさない。既存の登録外技能IDは保持する。戦略・戦闘の計算や保存形式は変更していないため、照合値7本の個別確認は対象外。

## 範囲検査

```
OK  docs/codex/reports/2026-12-04_issue-765-person-strategy-skills.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-765-person-strategy-skills.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/scenario_person_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_person_editor.gd）
OK  prototypes/09_strategy/tests/check_strategy_person_editor.gd（許可：prototypes/09_strategy/tests/check_strategy_person_editor.gd）
結果：OK 4 件、NG 0 件
```
