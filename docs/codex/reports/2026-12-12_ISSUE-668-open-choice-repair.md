# 作業報告：#668 保存済みの選択肢の参照切れを復旧する

- 担当 Codex。起点 `50d342bea4abf2a362e1a3b87947225478046863`。枝 `codex/668-open-choice-repair`。
- 正式仕様 `docs/codex/tasks/ISSUE-668-open-choice-repair.md`。別登録 `8e3c558f`。
- [#668 の担当記録](https://github.com/ButaMonky/vahren-extension/issues/668#issuecomment-7633129933) · [#228 の担当記録](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7633130559)
- 作業コピー `C:/Users/Saito/.codex/worktrees/event-editor-1137-audit/vahren-extension`。

## 結果

制作の「ファイル → 開く…」から、選択肢の行き先だけが切れている通常の作品を編集用に開く。既存の「作品の検査」が表示され、「問題の場所へ」で該当する「選んだ先」に進む。

行き先を直すまでは、通常読込・保存・配布・試遊と章の下見が止まる。選択肢の行き先が空欄や型不正の文書、選択肢以外の参照も切れている文書は、編集用の読込でも拒否する。読込失敗時に編集中の作品は差し替えない。

| ファイル | 内容 |
| --- | --- |
| `scenario_authoring.gd` | 制作画面から呼ぶ `open_for_editing(path)` を追加。制作用読込だけの許可を検証に伝える |
| `scenario_event.gd` | 選択肢が指す場面の実在だけを制作用読込時に許容 |
| `strategy_map_editor.gd` | 編集用の読込から既存の作品検査を表示 |
| `editor_issue_668_open_choice_repair.gd` と UID | 通常メニューの読込から、検査・修復・保存・再読込・配布・試遊と不正文書の拒否を確認 |

## 確認方法

Windows Godot 4.7.2、ヘッドレス・音声 Dummy、隔離したプロフィール。元の欠落文書と保存環境は試験専用。

1. 選択肢の行き先だけが切れた作品を通常の「開く」で選択。自動で表示された検査を確認する。
2. 修復前の通常保存と配布の拒否を製品の文書APIで確認する。制作の試遊と章の下見をボタンから押し、止まることを確認する。
3. 検査から該当する行き先を選び直す。別の選択肢の行き先、元JSONのSHAを比較し、再検査で欠落が消えることを確認する。
4. 通常の別名保存と再読込、配布を書き出した後の厳格読込、制作画面からの試遊開始を確認する。空欄・型不正や別種類の分岐欠落を混ぜた文書では従来の文書が維持される。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `editor_issue_668_open_choice_repair` | 21 | 0 |
| `editor_repair_draft_save` | 39 | 0 |
| `editor_issue_668_choice_links` | 10 | 0 |
| `check_no_valid_choice` | 18 | 0 |
| `editor_story_route_inspector` | 9 | 0 |
| `check_export_no_valid_choice` | 8 | 0 |
| `check_portable_scenario` | 27 | 0 |
| `check_scenario_asset_repair` | 84 | 0 |
| `check_issue_668_paths` | 23 | 0 |
| `editor_issue_668_navigation` | 51 | 0 |
| `check_strategy_project_inspector` | 32 | 0 |
| **合計** | **322** | **0** |

本体変更前の専用試験は「ファイルメニューから参照切れの作品を開く」で失敗。修正後の全試験と製品スクリプト3件の構文確認は終了0・標準エラーなし。独立レビューで製品の指摘なし。指摘を受け、修復後の再検査の試験を足し、各回で固有の試験フォルダーを使用した。正式仕様書は承認済みの保護文書の追加として分け、製品・試験・報告の範囲検査は NG 0。

## 残り

選択肢以外の接続切れ、戦場内部を含む素材の改名・置換・修復、移設後の通常戦闘と会話の包括受入は #668・#1137 で継続。今回の試験は配布ファイルの厳格読込と修復後の制作側の試遊開始までを確認した。
