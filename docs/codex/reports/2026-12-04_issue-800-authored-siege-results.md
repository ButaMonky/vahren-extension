# 移した作者作品の攻城直前セーブから八つの結末を確認

## 1. まとめ

#800、親 #676。空から戦略地図・人材・章を作者画面で組み直し、書き出した作品を移してから、両勢力で野戦・街の改名・山道の開通・城の浮上を経て攻城直前に保存した。各勢力の同じセーブから敗北・撤退・時間切れ・勝利に進めた。製品コードは変更していない。

起点 `9eb00c6e820f045e6bd61977cb212416d4e68981`。作業場所 `%LOCALAPPDATA%/Temp/vahren-lua-author-reference-671`。

## 2. 結果

| 選んだ勢力 | 敗北 | 手動撤退 | 時間切れ | 勝利 |
| --- | --- | --- | --- | --- |
| 汐杭の舟組 | 防衛側が1587刻みで勝利 | 6刻みでEnter | 60刻みで防衛勝利 | 1274刻みで決着、門破壊407、入城475 |
| 岬守の烽火隊 | 防衛側が538刻みで勝利 | 6刻みでEnter | 60刻みで防衛勝利 | 1691刻みで決着、門破壊454、入城541 |

敗北は予備番1隊を出し、通常の戦闘計算で決着を待った。手動撤退は決着前に戦闘画面へEnterを送った。時間切れの枝だけ、再開した試遊中の城の制限を2秒にして通常戦闘で待った。配布作品と攻城直前セーブは300秒のまま。非勝利では城の領有と結果を区別し、実戦で数えた生存兵が出撃元へ帰還すること、作者が接続した専用会話・結末が画面に出ることを確認した。その後、同じ攻城直前セーブから勝利し、各勢力の結末を読んだ。

## 3. 確認

同じWindows PC上でプロファイルを分けた。別PCまたはホストの検証は #676 に残す。再現は `--path prototypes/09_strategy --script res://tests/editor_returning_tide_authored_siege_results.gd`。試験で作成したデータとセーブは後片付けする。戦闘計算と地図の読み書きは変更していない。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| Godot 4.7.2 ヘッドレス | 685 | 0 |
| Godot 4.7.2 OpenGL Compatibility、実画面1920×1080 | 686 | 0 |

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-800-authored-siege-results.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/editor_returning_tide_authored_siege_results.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_authored_siege_results.gd）
結果：OK 2 件、NG 0 件
~~~
