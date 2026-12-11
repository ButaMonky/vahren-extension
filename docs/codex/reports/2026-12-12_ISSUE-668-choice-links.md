# 作業報告：#668 選択肢の参照切れを行ごとに直す

- 担当 Codex。起点 `261e0f3171cc6b37b26a7ad79a1a71f5ec8a4689`（`prototypes-02-09`）。枝 `codex/668-choice-link-repair`。
- 正式仕様 `docs/codex/tasks/ISSUE-668-choice-link-repair.md`、承認を記録した登録コミット `ef2df4b9`。
- [#668 の担当記録](https://github.com/ButaMonky/vahren-extension/issues/668#issuecomment-7632858591) · [#228 の担当記録](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7632859239)
- 作業コピー `C:/Users/Saito/.codex/worktrees/event-editor-1137-audit/vahren-extension`。

## 1. 修正

同名の選択肢が同じ欠落先を指していても、「作品の検査」に該当する行を個別に出す。「問題の場所へ」を押した時点の選択肢と行き先を照合し、現在の「選んだ先」を表示して選択する。行を外した場合や、検査後に別の欠落先へ変えた場合は、一覧の更新を先に行う。

| ファイル | 変更 |
| --- | --- |
| `scenario_project_inspector.gd` | 選択肢ごとの診断と再照合 |
| `scenario_event_editor.gd` | 既存の行き先欄を選ぶ `focus_choice_destination(index)` を追加 |
| `strategy_map_editor.gd` | 再照合で確定した行の欄へ移る |
| `editor_issue_668_choice_links.gd` と UID | 検査、並べ替え、該当欄への移動、片方だけ修復、古い行の失効の試験 |

## 2. 確認

Windows Godot 4.7.2。隔離プロフィール、ヘッドレス・音声 Dummy。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `editor_issue_668_choice_links` | 10 | 0 |
| `check_strategy_project_inspector` | 32 | 0 |
| `editor_story_route_inspector` | 9 | 0 |
| `editor_event_choice_reorder` | 28 | 0 |
| `check_same_text_choices` | 31 | 0 |
| `check_no_valid_choice` | 18 | 0 |
| `check_issue_668_paths` | 23 | 0 |
| `editor_issue_668_navigation` | 51 | 0 |
| `editor_battle_scene_map_handoff` | 11 | 0 |
| `editor_event_empty_choice` | 18 | 0 |
| **計** | **231** | **0** |

専用試験は修正前に「同名でも欠落が2行出る」で意図どおり失敗した。修正後の最終試験では、既存の「↓」を使って並べ替え、古い検査一覧から現在の2行目へ移動し、該当行だけを直した。同じ行の行き先を別の欠落先に変更した場合と、行を同じ値の別の行で置き換えた場合も、古い指摘から誤移動しないことを確認した。

回帰の通常検査試験で一度だけ終了時のエンジンの解放警告が2件出た。単独再実行は51項目合格で標準エラーは空。初期化の素材スキャンでは既存のUIDがキャッシュから再生成されたという警告が出た。製品差分に属さない生成ファイルは別の場所へ退避した。

製品スクリプト3件の check-only は終了0・標準エラーなし。実装・試験・報告の範囲検査は NG 0。保護された正式仕様書は登録コミット ef2df4b9 に分けた。

独立レビューで実装上の支障は指摘されなかった。指摘を受け、同じ行が別の欠落先を指す場合の専用試験を追加した。

## 3. 残り

- 保存済み文書の側で選択肢の行き先が既に切れている場合、制作画面の「開く」から修復に入る経路が必要。今回の試験は編集中の作品から始めた。
- 戦場に埋めた素材の案内と、地形・組み物・人材・技・骨・音・字幕を含む #1137 の移設・通常戦闘・会話は継続する。
