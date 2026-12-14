# #1644 テキストの数値欄とフォント

第1段階、部分実装。wave1226、codex/1644-text-face、起点e5e23427、仕様238b58c3。実装・試験・画像はこの報告と同じコミット。

![実機と開発版のテキスト設定を等倍で比較](images/issue-1644-text-face.png)

左は作者提供のAviUtl2 2.1.21a 1920×1200、中央と右は開発版1920×1080。右の設定欄を切り出した。同梱説明書のテキスト節も参照。新規テキストのサイズ40、字間、行間、表示速度、フォント、文字色、影・縁色の順。フォント行は高さ22px。演出の音量は「その他」の補助表示へ。既存のサイズ未指定の帯は44を維持。

## 操作と実装

- cutscene_editor、object_inspector、sample で既存の数値入力・履歴を使用。試すときはテキストを選択してサイズと字間を調整し、フォントを選び、取り消しで元に戻す。
- cutscene_text_face.gd を追加。add_row がOS書体を列挙し、選択名を font_family に保持。外部書体のパスは残し、先頭項目で戻せる。styled、metrics、advance、draw_spaced、wrap_spaced は書体と端数を扱う。
- cutscene_canvas の text_step と wrap_text_lines、object_geometry、timeline_diagnostics で本文と選択枠、収まりの確認に同じ数値を使う。

## 確認

Windows、Godot 4.7.2、隔離画面・無音。初回の型指定漏れを修正。独立レビュー指摘の既存サイズと小数の丸めを修正し再確認。editor_issue_1644_text_rows 38件（1920×1080と1366×768、並び、実際の数値変更、選択枠、字間0.4で改行、書体変更と履歴、折り畳み）、check_issue_1198_text_fit 15件、editor_cutscene_text_objects 8件、check_cutscene_text_objects 48件、editor_cutscene_short_caption 8件。計117件合格。

## 残る差

表示速度0の表記、色欄、文字装飾・揃え・B/Iの横並び、本文下の3チェック、同解像度での全面比較、作者確認。数値範囲と行送りは開発版の設定で実機との一致未確認。OSフォントの別PCでの再現は導入状況に依存。字間の端数を伴う自動改行は文字境界で処理し、複雑な合字や禁則処理の一致は未検証。
