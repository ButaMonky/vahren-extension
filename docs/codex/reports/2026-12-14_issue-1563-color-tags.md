# #1563 台詞・テキストの色の印と色の名前の表（監査 C1・C2）

ブランチ `claude-duet/dialogue-color-tags`（起点 `origin/prototypes-02-09` の `e8454ae2`）。仕様は監査 `audit-color.md` の C1・C2。作者の決定（2026-12-13）どおり AviUtl2 に合わせた。

## できたこと

- **色の印（C1）**：テキストの物の本文で、次の印が使える。
  - `<#RRGGBB>`：そこから後の文字の色を変える。
  - `<#RRGGBB,RRGGBB>`：文字の色と縁取りの色をいっしょに変える（縁取りは、物の「縁取りの太さ」が 0 より大きいときだけ見える）。
  - `<#名前>`：色の名前の表の色（例 `<#red>`）。縁取りの側にも名前を使える（`<#red,blue>`）。
  - `<#>`：元の色（物の「文字色」「縁取りの色」）に戻す。
  - 印は文字に数えない。文字送り・`<p>` のクリック待ち・`<w秒>` の時刻は、印を取り除いた文字で数える。
  - 印として読めないもの（`<#zz>`、桁の足りない色コード、表に無い名前、閉じていない `<#`、改行をまたぐ印）は、文字のままそのまま見せる。`<<` は今までどおり「<」そのもの。
  - 印の色は RGB だけを変え、透明度は物の文字色・不透明度のものを使う。
- **描く所**：演出の見本（`cutscene_sample.gd`）が色の区間を `color_runs` として描く側へ渡し、`cutscene_canvas.gd` が区間ごとに色を変えて描く。編集画面の下見と遊ぶ画面（戦略・戦闘の演出）は同じ描き方なので、両方で効く。
- **色の名前の表（C2）**：`data/strategy/color_names.json`。読むのは `cutscene_color_names.gd`。
  - 置き場所の理由：演出の本文や絵は、どの作品でも `data/strategy/` を基準に読んでいる（`cutscene_canvas.gd` の `SOURCE_BASE`）。遊ぶ画面も編集画面もここを読み、書き出しの対象（`*.json`）にも入るので、いちばん簡単に両方から同じ表を使える。
  - 既定のパレットの左の列と同じ8色（white・red・yellow・green・aqua・blue・magenta・black）を最初から入れた。
  - 編集画面の「色設定」でパレットの色にプリセット名を付けると、その名前と色を表にも書き写す。名前を外しても表からは消さない（使っている台詞が文字のまま出てしまうため）。
  - 表を書き換えると、本文の読み方の作り置きを捨てて読み直すので、色を直すと全部の台詞に効く。
- **Ctrl＋Space（C1 の入力補助）**：テキスト編集のパネル（`cutscene_detail_panel.gd`）で、`<#` の後ろにカーソルがあるときに Ctrl＋Space を押すと、表の名前の候補を色見本つきで出す。選ぶと名前を入れ、閉じていなければ `>` も足す。印の外では何もしない。
- **まとめて入力**：台詞をまとめて入力するとき、正しい色の印は残し、それ以外の「<」は今までどおり文字にする。

## 変えたファイル

- 新規：`scripts/strategy/cutscene_color_names.gd`、`scripts/strategy/cutscene_color_tag_hint.gd`、`data/strategy/color_names.json`、`tests/editor_issue_1563_color_tags.gd`
- 変更：`cutscene_message.gd`（読み方）、`cutscene_sample.gd`（+3行）、`cutscene_canvas.gd`（+20行）、`cutscene_color_palettes.gd`（+17行）、`cutscene_detail_panel.gd`（+8行）
- `cutscene_editor.gd` は触っていない。

## 試験

- 新しい試験 `tests/editor_issue_1563_color_tags.gd`：headless で成功 52・失敗 0。xvfb-run の実描画では画素の色の確認が増えて成功 54・失敗 0（前の4文字が赤、後ろの4文字が白で描かれる）。
- 関係する既存の試験（すべて失敗 0）：`check_cutscene_text_objects`、`check_cutscene_text_waits`、`check_cutscene_scene_waits`、`check_cutscene_time_units`、`check_issue_1541_grapheme_timing`、`check_issue_1541_battle_text_resume`、`check_issue_1198_text_fit`、`check_scenario_event`、`check_dialogue_resume_by_text`、`check_battle_dialogue_pause`、`editor_cutscene_message`、`editor_cutscene_line_style`、`editor_cutscene_caption_style`、`editor_cutscene_property_panel`、`editor_issue_1543_text_font`、`editor_issue_1643_*` の色の試験。
- 照合値は変わらない：`check_strategy.gd` hash=9d4e0516a15f36f1、`check_determinism.gd` tick=2942 winner=1 hash=cb28a9fe94cc8b20。
- `acceptance/editor_twenty_line_dialogue_*` は作者側の試験用フォルダー（環境変数）が要るので、この環境では動かせない（今回の変更と関係なく失敗 1）。`check_reveal` は地図の網点の試験で、実描画が要る。

## やっていないこと・決めたこと

- `<#RRGGBB>` のあとで縁取りの色をどうするかは説明書に書かれていないので、縁取りの色はそのまま残す作りにした（`<#>` で両方戻る）。実機で確かめたい。
- 名前は大文字と小文字を区別する。6桁の16進数に見える名前（例 `facade`）は色コードとして読む。
- 表に無い名前を作品の検査で知らせる注意はまだ無い（今は文字のまま見えるので気づける）。
- 台詞の履歴（バックログ）は今までどおり文字だけを記録し、色は残さない。
- まとめて入力の窓（`cutscene_editor.gd`）では Ctrl＋Space の候補を出していない（Codex が編集中のファイルのため）。
- AviUtl2 の `<p…>`（文字の位置）は、このゲームでは今のままクリック待ちの意味（監査の注意どおり、違いとして記録だけ）。
