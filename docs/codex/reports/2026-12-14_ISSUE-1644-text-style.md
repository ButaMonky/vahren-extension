# #1644 本文の上に装飾・揃え・B・Iを配置

第1段階、部分実装。wave1226 / codex/1644-text-style、起点372a41d5、仕様d01410d8。実装、試験、報告は同じコミット。

![テキスト設定の等倍比較](images/issue-1644-text-style.png)

左は作者提供のAviUtl2 2.1.21a（1920×1200）、中央と右は開発版（1920×1080）。影・縁色の下の高さ22pxの一列と本文欄を比較。装飾7種は同梱説明書のテキスト節、揃え18種は提供資料の日本語文字列の参照順を確認。実機で全項目を押した比較は未了。

## 変更と操作

- cutscene_editor、cutscene_text_style の add_row、add_body で装飾と揃えの選択、太字・斜体の併用、本文の独立スクロールを接続。従来の台詞の揃えは補助欄で扱う。
- cutscene_sample から選択した text_style を渡し、cutscene_text_face と cutscene_canvas で表示。cutscene_object_geometry、cutscene_timeline_diagnostics と基準点を共有。valid、decoration_index、default_plain、outline、shadow、vertical、baseline は選択値・装飾・文字位置を扱う。
- 手操作は新規テキストに複数行を入れ、縦書きと横書きの切替、影、B/Iの同時選択、片方の取消を確認する。

## 試験

Windows、Godot 4.7.2、隔離画面・無音。editor_issue_1644_text_style 82件、editor_issue_1644_text_rows 38件（1920×1080と1366×768）、editor_cutscene_caption_style 41件、editor_cutscene_text_objects 8件、editor_cutscene_short_caption 8件、check_issue_1198_text_fit 15件。計192件成功。既存の字幕試験は初回に縁色の画素で2件失敗。新規の標準文字と話し手付きの台詞を分けて再試験。明示した装飾は優先する。独立レビュー指摘の再読込後の影と同じ候補の再選択を修正し再レビュー済み。

## 残作業

影・縁・角・B/Iは開発版の近似。縦書きは改行ごとに右から左へ列を並べ、書記素ごとに描画する。縦専用の字形、句読点や欧文の向き、折り返し位置、収まりの警告での列番号は実機と未照合。文字色欄、表示速度の未指定表記、本文下3項目、同一解像度の全面比較、作者確認が残る。
