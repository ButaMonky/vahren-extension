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

## 追記：テキスト効果見出しのツールチップ（Dot）

[#228 担当・範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7713792166)。起点 `e40cb7357d8ac15d48354045020578d3872d05fc`、独立枝 `dot/1644-text-effect-heading-tooltip`、作業場所 `<作業領域>/heading-tooltip-e40cb735-z2/repo`。

- AviUtl ExEdit2 2.1.21a 同梱 `Default.aul2`（SHA256 `58b7983222644a01b76ebb3540ca717f817d27171ee5f2cd5501e16da0d60a04`）の `[Tips.テキスト]`、34行目 `effect.name` を確認。効果設定見出しのホバー経路から、該当するカテゴリの `effect.name` を読み出して共通ツールチップに渡すことを既存の静的資料でも照合した。
- `cutscene_object_inspector.gd` のテキスト効果グループ `StoryInspectorFold_object` にだけ、「テキストを表示します」「テキストには各種制御文字が利用出来ます」を改行して表示。全体見出しの帯名・クリッピングの注意、描画グループ、他の効果、数値・色・装飾、改名、開閉、台本・履歴は従来どおり。
- 正式仕様 `ISSUE-1644-text-face.md` は未変更。専用試験 `editor_issue_1644_text_rows.gd` は従来の38項目を残し、二つの解像度で18項目を追加した。使用した製品 blob `22c315fb32a67ddebabf410467591f577dd7824f`、同試験 blob `725e987e1fc9f9dd63c9df369546bfaae2dc9c44`。

| 検証 | 変更前 成功／失敗 | 変更後 成功／失敗 |
|---|---:|---:|
| 専用の非描画比較（仮想解像度1920×1080と1366×768） | 50／6 | 56／0 |
| 専用試験そのまま・隔離実描画（OpenGL 互換） | 対象外 | 56／0 |
| 補足：EXの実ツールチップを合成ホバーで観測 | 対象外 | 24／0 |
| 独立の非描画 A/B（実 Board、同一フィクスチャ） | 72／10 | 82／0 |

Windows、Godot 4.7.2、Dummy音声。専用非描画比較は外部の派生試験で描画待機だけを2回の `process_frame` に置換。変更前の6不一致は両解像度の通常、折りたたみ中、再選択後の文言だけ（終了1）。変更後は終了0、標準エラー0。対象以外の帯、全体・描画見出し、クリッピング案内、折りたたみと再展開、作品と履歴は変更前後で成功。製品・専用試験・補足試験の構文確認は各終了0、標準エラー0。

隔離実描画は 06:07:56～06:08:19 JST、補足ホバーは 06:08:20～06:08:41 JST。二つの論理解像度の専用試験で所有窓クライアント1280×720／910×512、DPI144を観測。別の補足試験で局所見出しの開・閉×2解像度の4条件すべてで、実ツールチップの Label が改行込みで一致し、出現前・離脱後は不在。論理ポップアップ320×53。検出471～520msはEX試験の表示確認時点で、AviUtl2の待機時間やタイミング一致を示さない。いずれも終了0、Godot・監視の標準エラー0。専用の別デスクトップを使い、監視904サンプルで入力デスクトップの切替・試験PIDの通常デスクトップ最前面を観測しなかった。

独立静的レビュー：同梱文言と改行位置、製品の前後行、変更対象をテキスト効果グループだけに限定していることに指摘なし。独立非描画試験は同じ起点と製品で、全体を閉じても局所閉状態を維持、別帯からの再選択、全体の帯名・描画・窓設定・クリッピングの警告（親子）、本文サイズと履歴を追加照合。変更前の10不一致はすべて旧文言で、終了1→0、両標準エラーなし。

手操作での確認：テキスト帯を選び、本文設定の `テキスト` 見出し（上端の全体見出しではない）へ移動し、改行した案内を確認。見出しを閉じて開き、効果を選び直しても同じ。描画見出しと他の効果には従来の案内が出る。

AviUtl2は設定と静的な表示経路を確認した。実機でのホバー範囲、待機時間、表示位置、外観、言語上書きは今回未確認。EXの他の操作やツールチップを同時に合わせたものではない。

範囲検査（起点との差分、正式 `ISSUE-1644-text-face.md`）：

```text
OK  docs/codex/reports/2026-12-14_ISSUE-1644-text-face.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd）
OK  prototypes/09_strategy/tests/editor_issue_1644_text_rows.gd（許可：prototypes/09_strategy/tests/editor_issue_1644_text_rows.gd）
結果：OK 3 件、NG 0 件
```
