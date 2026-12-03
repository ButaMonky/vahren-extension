# #420 作った人材から別のIDの人材の下書きを作る

- 担当：Claude
- 起点：68888313546cdb40fad2dcf447037eaa4af54086（作業中に 3ff74e4 へ早送り。競合なし）
- 枝：claude/duplicate-author-person
- 変更したファイル：`prototypes/09_strategy/scripts/strategy/scenario_person_editor.gd`、`prototypes/09_strategy/tests/editor_strategy_person_duplicate.gd`、この報告書

## やったこと

- 人材の窓の一覧の下に「複製して追加」を足した。選んでいる人材を `duplicate(true)` で写した下書きを作り、所属・初期配置・隊長と配下の兵種・兵数・レベル・技・装備（およびその他の欄）を引き継ぐ。配列・辞書は元と共有しない。
- IDは元のIDに `_2`、`_3` … を付けた未使用のものを提案する（元が `xxx_2` なら `xxx_3` から）。下書きの間はIDを直せる。表示名は「元の名前（複製）」。
- 「下書きをやめる」を足した。追加していない下書き（新規・複製とも）を捨て、直前に選んでいた人材の表示に戻る。作品は変えない。
- 「追加」は下書きをもう一度写してから作品に入れる（追加後の編集と作品の値を共有しない）。
- 兵種と配属の窓、保存形式は変えていない。

## 試験

| 試験 | 結果 |
| --- | --- |
| tests/editor_strategy_person_duplicate.gd（新規） | 成功 24、失敗 0 |
| tests/editor_scenario_person_search.gd（#403） | 成功 11、失敗 0 |
| tests/check_strategy_person_editor.gd | 成功 18、失敗 0 |
| tests/check_strategy_project_inspector.gd | 成功 30、失敗 0 |
| tests/editor_blank_project_campaign.gd | 成功 62、失敗 0（Linux の .so を今のソースから作り直して実行。下記） |

新しい試験で確かめた主な点：元の人材が変わらない／下書きの間とやめた後、窓を閉じた後は人数が変わらない／追加して保存し開き直すと元と複製の両方のIDがあり、検索で両方を選べる／複製の技・装備を変えても元に伝わらない（保存後も別々）／絞り込んだ一覧の人材からも複製できる。

画面：`VAHREN_PERSON_DUPLICATE_CAPTURE=<png>` で 1920×1080 の複製画面を書き出せる。

## 範囲外で気づいたこと

- リポジトリの `bin/libbattle.linux.x86_64.so` が今の C++ より古く、`editor_blank_project_campaign.gd` が `get_fixed_strikes` が無いと止まる。Linux で試験するときは作り直しが必要。この PR では .so を含めていない。

## 未確認

- Windows の実機での操作（作業環境の xvfb で確認）。
