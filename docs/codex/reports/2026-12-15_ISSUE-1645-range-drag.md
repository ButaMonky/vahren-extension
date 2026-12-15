# #1645 Ctrl＋Shiftで選んだ範囲の移動

Codex、2026-12-15、第1段階。C:/Users/Saito/.codex/worktrees/wave1226/vahren-extension で prototypes-02-09 の 79ba2e53 から codex/1645-range-drag を作成。仕様 docs/codex/tasks/ISSUE-1645-range-drag.md は b7b78057。実装・試験・画像は本報告と同じコミット。PRはこのブランチから提出し #228 に番号を記録。

## 結果

Ctrl＋Shiftで帯本体をつかむと、Ctrl選択がない場合はその帯、ある場合はクリック時と同じ矩形に入る帯を動かす。離すまで台本を変えず、離した後も移した帯全体を次の操作対象に保つ。設定対象、時刻、操作する段を維持する。

実機 AviUtl2 2.1.21a の隔離窓にマウス入力を送り、保存結果と削除・取消で確認した（矩形選択330〜332）。Layer1に40〜99、140〜199、240〜299、Layer2に80〜159、200〜259、300〜379。1px/コマで最初の帯の60コマ目から操作。

| 条件 | 実機結果 |
|---|---|
| 選択なし、右15px | 最初だけ55〜114 |
| 最後のみ、または最初と最後をCtrl選択、右15px | 6本すべて＋15 |
| 右2px、または右下に各3px | 移動なし |
| 右4、5、8px | 各44、45、48コマから |
| 右10px、下32px | Layer2の20〜79 |
| 左15px | Layer1の20〜79 |

開発版の移動中。6本を右に15コマ移し、赤線は379コマのまま。

![開発版](images/issue-1645-range-drag.png)

## 変更と検証

- prototypes/09_strategy/scripts/strategy/cutscene_editor.gd で範囲クリックと移動の対象計算を共通化。通常の移動ガイドと確定処理を使用。公開関数の追加なし。
- prototypes/09_strategy/tests/editor_issue_1645_range_drag.gd と上記画像を追加。Godot 4.7.2、隔離デスクトップ、gl_compatibility、Dummy、1920×1080と1366×768。res://tests/ 以下を --script で個別実行。
- 初回は76成功72失敗。修正後148成功。独立レビューで斜め微動がキー範囲に入る指摘を受け、軸ごとの最大変位で統一。再レビューで必須修正なし。段の検査追加時、明示カーソル未設定を見落とし16失敗。実際の貼付先を返す _paste_layer() に修正後168成功。追加で4px境界と鍵付きの組も検査。
- 最終結果 専用196件、既存152件、計348件成功、失敗0。既存 shift_box 26、ctrl_selection 37、ctrl_drag 28、#1619 band_selection 41、drag_gap 20。
- 実機30fpsと開発版60fpsでフレームと位置を比較。5・8pxは実機のみ。Esc、鍵付きの組、履歴は開発版側の保護確認。作者の手操作、全倍率での比較、帯端のCtrl＋Shiftは未確認。次は帯端。
