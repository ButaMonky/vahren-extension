# #1563 色設定のパレットを「1パレット1ファイル」で保存する（AviUtl2 に合わせる）

- ブランチ：`claude-duet/palette-files`（`prototypes-02-09` の `434b0807` から）
- 元の仕様：`aviutl2-spec/color-palettes.md` 1〜6 章（6 章の違い 1・2）、`ghidra-findings.md` 7 章、`audit-color.md`

## 困っていたこと
- 全部のパレットを `user://cutscene_color_palettes.cfg` 1つにまとめて保存していた。AviUtl2 は 1 パレット 1 ファイル（`名前.palette`）と、選んだパレットの記録（SelectPalette）に分かれている。
- 切り替えメニューは作った順で、ラベルは項目の説明（ツールチップ）に出るだけだった。AviUtl2 は名前順で、ラベルは置き場所（`\` で区切ると多階層の子メニュー）。

## したこと（`scripts/strategy/cutscene_color_palettes.gd` だけ。`cutscene_editor.gd` は変えていない）
- 置き場所：エディタのデータフォルダとして `user://cutscene_palettes/` に `名前.palette` を置く。起動時に `*.palette` を全部読む。1 つも無ければ「default」を作って保存する。
- ファイルの形：1 マス 1 行で `番号=rrggbb`、プリセット名があれば `番号=rrggbb|名前`。色は小文字の 16 進 6 桁、改行は CRLF、文字は UTF-8。
- 選んだパレット：`user://cutscene_color_settings.cfg` の `[color] SelectPalette` に名前で残す。
- 既定のパレット「default」：仕様の表どおり 8 行（white・red・yellow・green・aqua・blue・magenta・black）を明るさ 8/8〜1/8 の 8 マスにし、値は「0〜1 × 255 を四捨五入」で作る（例：red の 2 マス目 `df0000`）。名前は各行の先頭だけ。
- 切り替えメニュー：名前順（大文字と小文字は区別せずに並べる）、今のパレットにチェック、区切りのあと「新しいパレットを作成」「パレット名を変更」。ラベルのあるパレットはラベルの子メニューに入れ、`\` で多階層にする。
- 作成・名前の変更：名前の変更はファイル名を変える（古いファイルを消して新しい名前で書く）。同じ名前（大文字と小文字は区別しない）は確認し、「はい」で上書きする。ファイル名に使えない文字（`\ / : * ? " < > | %`）は断る。
- 保存は変わったパレットのファイルだけを書き直す（別名に書いてから置き換える）。
- 前の形からの写し：パレットのフォルダがまだ無いときだけ、前の `cutscene_color_palettes.cfg` の中身をパレットごとのファイルに写し、選んでいたパレットも記録する。前のファイルは消さない。
- 試験用に置き場所を変数（`folder`・`settings`・`old_file`）にし、`use_folder(フォルダ)` でまとめて切り替えられるようにした。

## 未確認のところ
- 未確認：マスの番号は 0 始まりにした（AviUtl2 が 0 か 1 かは不明）。
- 未確認：ラベルの保存先。パレットのラベルはファイルの先頭行 `label=…`、マスのラベル（プリセット名の窓の「ラベル」）は行の 3 つ目 `番号=色|名前|ラベル` にした（AviUtl2 では不明）。そのため、プリセット名とマスのラベルには `|` を使えないようにした。
- 未確認：SelectPalette を名前で持つか番号で持つか。名前で持つことにした。
- 未確認：名前順の比べ方（大文字・小文字、数字の扱い）。子メニューは、その中の最初のパレットの位置に置いた。
- 未確認：新しいパレットの中身は今までどおり「今のパレットの写し」。
- 入れていないもの：切り替え・作成・改名のときのログの 1 行（「change palette : 名前」など）。エディタのログ表示の作りが決まってから足す。

## #1914（台詞の色タグ）との関係
- #1914 は取り込み済み（このブランチに最新の本線を取り込んだ）。試験 `editor_issue_1563_color_tags.gd` は `Palettes.use_folder(一時フォルダ)` に直し、フォルダの中身を消す後片付けを足した（成功 54・失敗 0）。
- 取り込み前のメモ：#1914 の `load_palettes(file)` の `names_path = ColorNames.FILE if file == FILE else ""` がそのまま効くよう、`load_palettes(file)` の形と `FILE`（今はパレットのフォルダ）の名前は変えていない。試験の一時フォルダは `FILE` と違うので、ゲームの色の名前の表には書かない。
- #1914 の試験 `editor_issue_1563_color_tags.gd` は `load_palettes("user://…cfg")` を呼んでいる。取り込み後は `Palettes.use_folder(一時フォルダ)` に直し、フォルダの中身を消す後片付けが要る。

## 変えた既存試験
- `tests/editor_issue_1643_color_palettes.gd`：一時の `.cfg` の代わりに `use_folder` で一時フォルダを使う。最後の「読み込めたパレットの選択を維持」は、読めない行だけのファイルを足しても名前で選び直すことを確かめる形にした。
- `tests/editor_issue_1563_palette_details.gd`：同じく一時フォルダに。「切り替えメニューでラベルを見られる」（説明に出す）は「ラベルは子メニュー」に変えた。「ラベルの無い前の保存を読む」は「ラベルの無いマスの行を読む」に変えた。
- `tests/editor_issue_1563_menu_settings.gd`：色の候補用のパレットを一時フォルダに置き、最後に消す。

## 試験（xvfb）
| 試験 | 前 | 後 |
|---|---|---|
| editor_issue_1563_palette_files（新しい） | なし | 成功 33 / 失敗 0 |
| editor_issue_1563_palette_details | 41 / 0 | 41 / 0 |
| editor_issue_1563_menu_settings | 47 / 0 | 47 / 0 |
| editor_issue_1643_color_palettes | 20 / 0 | 20 / 0 |
| editor_issue_1643_color_picker | 54 / 0 | 54 / 0 |
| editor_issue_1643_color_code | 27 / 0 | 27 / 0 |
| editor_issue_1643_color_row | 21 / 0 | 21 / 0 |
| editor_issue_1643_color_target | 27 / 0 | 27 / 0 |
| editor_issue_1643_multi_color | 26 / 0 | 26 / 0 |
| editor_issue_1563_color_tags（#1914） | 54 / 0 | 54 / 0 |

- どれも SCRIPT ERROR なし。
- 照合値は変わらない：check_strategy `hash=9d4e0516a15f36f1`、check_determinism `CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20`。
- 注意：エディタを作る試験（パレットの場所を切り替えていないもの）は、実行した PC の `user://cutscene_palettes/` に default を作る。実際にエディタを開いたときと同じ動き。
