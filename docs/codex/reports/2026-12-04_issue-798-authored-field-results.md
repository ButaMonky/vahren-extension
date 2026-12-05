# 作者が作り直した配布作品で野戦の結末を通す

## 1. まとめ

#798、親 #676。空の作品から戦略地図・人材・章を作者画面で組み直して書き出し、配布先を移した。ゲームのタイトルからその作品を開き、両勢力で敗北・手動撤退・時間切れを通常戦闘から戦略へ返した。防衛側の領有、出撃元に戻る生存兵数、出撃済みの状態、作者が接続した会話と専用の結末を確認した。製品コードは変更していない。

起点 `4c67664d134bcee825da329d07cbfa7307164855`。作業場所 `%LOCALAPPDATA%/Temp/vahren-lua-author-reference-671`。

## 2. 結果

| 選んだ勢力 | 敗北 | 手動撤退 | 時間切れ |
| --- | --- | --- | --- |
| 汐杭の舟組 | 防衛側が425刻みで勝利 | 決着前の0刻みでEnter | 60刻みで防衛勝利 |
| 岬守の烽火隊 | 防衛側が326刻みで勝利 | 決着前の0刻みでEnter | 60刻みで防衛勝利 |

移した作品の元の背景ファイルを退避し、配布側のファイルから開いた。敗北と撤退は各野戦の元の180秒制限を使った。最初の時間切れの試行では、何も指示しない場合でも攻め側が682刻みと625刻みで勝った。時間切れの再現には、移した作品を開き直して二つの野戦拠点の制限を画面で2秒に変更し、同じ配布先に別名で保存した。元の配布ファイルと、敗北・撤退の条件はそのまま。どちらの勢力も短い版を開き直し、戦闘エンジンの時計から時間切れになった。結果を戦略に直接注入していない。

試験は `editor_returning_tide_authored_field_results.gd`。ボタン操作、ネイティブ戦闘の刻み、戦闘画面のEnter入力、結果画面の表示を通す。勝利・攻城・章途中の再開は #783 で確認済み。今回の対象は野戦の非勝利3種。攻城での同3種と別の物理PCでの確認は今回実施していない。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| Godot 4.7.2 ヘッドレス、別プロファイル | 649 | 0 |
| Godot 4.7.2 OpenGL Compatibility、実画面1920×1080、別プロファイル | 650 | 0 |

再現は `--path prototypes/09_strategy --script res://tests/editor_returning_tide_authored_field_results.gd`。画面付きでは `--windowed --resolution 1920x1080 --rendering-driver opengl3`。戦闘計算、地図読み書き、既存試験には差分なし。

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-798-authored-field-results.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/editor_returning_tide_authored_field_results.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_authored_field_results.gd）
結果：OK 2 件、NG 0 件
~~~
