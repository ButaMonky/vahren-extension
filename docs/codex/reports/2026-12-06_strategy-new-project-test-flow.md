# 新規作品の作者試験で背景選択を通す

## まとめ

戦略地図の「新規」に背景選択が加わった後も、人材制作と新規作品の試験はメニューを選んだ直後に次の画面を開いていた。背景選択と次の画面が同時に排他的になり、実際の作品も新規に切り替わらなかった。

両試験に「白紙で始める」を押す操作を追加した。変更の破棄を確認するときは、ウィンドウが先に閉じるよう確認のボタンを押して次へ進む。既存の合格条件を維持した。

| Windows 1920×1080、Godot 4.7.2 | 変更前 | 変更後 |
| --- | --- | --- |
| check_strategy_person_editor | 成功10、失敗9、排他エラー | 成功23、失敗0 |
| check_strategy_new_project | 成功5、失敗2、排他エラー | 成功23、失敗0 |

実行後に排他窓のエラー、NG、リークがないことを確認。製品コード・保存形式への変更なし。範囲検査OK 4、NG 0。関連 #874・#1099。

起点 `9a3f6b2e801bb75e7958df055b1db29ae73e1a6d`。枝 `codex/strategy-new-project-test-flow`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-vt-author-audit-dec05`。

```scope
allow: prototypes/09_strategy/tests/strategy_menu_test_input.gd
allow: prototypes/09_strategy/tests/check_strategy_person_editor.gd
allow: prototypes/09_strategy/tests/check_strategy_new_project.gd
```
