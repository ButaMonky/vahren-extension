# #1645 Ctrl＋Shiftで帯の両端から範囲移動

2026-12-15 Codex。第1段階、C:/Users/Saito/.codex/worktrees/wave1226/vahren-extension。prototypes-02-09 の cf28f1a4 を起点に codex/1645-range-edges で作業。docs/codex/tasks/ISSUE-1645-range-edges.md は 90c7cc9f、実装と試験は本報告と同じコミット。PR番号は提出後 #228 に記録。

## 実機結果と変更

[実測333・334](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7724301035)。AviUtl2 2.1.21a の隔離窓にマウス入力を送った。前回 #2214 と同じ2段6本で最初の帯（40〜99）の左右端から1px内側をCtrl＋Shiftで右へ15px。保存した位置と削除・取消時の選択対象を照合。

- 事前のCtrl選択なしで最初のみ55〜114。最後のみ、または最初と最後を選択済みなら6本がすべて＋15。どの場合も長さを維持し、設定は最後、再生位置379、Layer2のまま。
- prototypes/09_strategy/scripts/strategy/cutscene_editor.gd の範囲移動開始と微動判定を左右端にも適用。通常の端操作、既存キーの範囲選択、空白からの矩形は変更なし。公開関数追加なし。
- prototypes/09_strategy/tests/editor_issue_1645_range_drag.gd で両端の当たり判定を先に検査。各帯の長さ・位置、移動中の計画、確定後の選択対象、設定、段、時刻、一括取消・やり直しを確認。

## 検証

Godot 4.7.2、隔離デスクトップで gl_compatibility、Dummy、--script res://tests/ 以下を個別実行。範囲移動は1920×1080と1366×768。
独立レビューで端の外側も確認するよう指摘を受けた。[実測335〜337](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7724417455) で1px/コマの原点x310を確認。40〜99の帯では32と107から移動し、31と108で動かない。Ctrl＋Shiftの帯判定だけ開始−8px以上、終了境界＋8px未満とした。再レビューで必須修正なし。

- editor_issue_1645_range_drag 508成功（外側追加前424成功）、editor_issue_1645_shift_box 26成功、editor_issue_1619_band_selection 41成功。最終差分で575成功、失敗0。
- 通常の複数端 editor_issue_1645_selected_edges は外側追加前249成功。追加時に通常判定が変わらないことを差分で確認。
実機の保存値と開発版のコマ位置を照合。作者の手操作、全倍率、隣り合う帯の境界でどちらをつかむかは未確認。
