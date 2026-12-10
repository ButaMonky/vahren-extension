# AGENTS.md（試作09：Godot・GDScript）

ルートの AGENTS.md と担当仕様書を優先。ここは試作09の Godot 実行・GDScript 固有の指示です。C++ を扱う場合は native/AGENTS.md も読む。GDScript の規則は GDScript を変更するときに適用する。

## Godot 実行手順

- Godot 4.7.2：
  - 画面つき：`%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe`
  - コンソール（出力が見える）：同じフォルダの `Godot_v4.7.2-stable_win64_console.exe`
  - `godot` というコマンドは無いので、上の場所を直接呼ぶ。
- 試作を開く：`--path prototypes/09_strategy`
- 初めて開くとき・クラスが見つからないと言われたとき：先に `--headless --path prototypes/09_strategy --import` を1回実行する。
- 確認用のスクリプトの実行：
  - 計算だけの試験（画面なし）：`<console.exe> --headless --path prototypes/09_strategy --script res://tests/<名前>.gd`
  - エディターの試験（描画が要る）：`--headless` を付けずに実行する（窓が一瞬開いて閉じる）。例：`<console.exe> --path prototypes/09_strategy --script res://tests/editor_check.gd`
- PowerShell の出力の日本語が文字化けすることがあります。結果はファイルに UTF-8 で書き出すと読みやすいです：
  `& $godot ... 2>&1 | Out-File -Encoding utf8 out.txt`

## 4. GDScript を書くときの注意（このプロジェクトで実際につまずいた所）
- Godot 4.7 は「型が決まらない `:=`」をエラーにします。辞書や配列から取り出した値・`get()` の戻り値・三項演算子の結果などは、`var x: int = ...` のように**型を書く**。
- 変数の名前を、親クラスのメソッドや組み込みの名前と重ねない（例：`_set`・`events`・`name` は避ける）。重ねると警告がエラーになることがあります。
- 1行で書ける短い関数でも、コメントで「何のためか」を日本語で書く。
- ラムダ（`func(): ...`）を関数の引数の途中で何行にもわたって書くと、構文エラーになりやすい。長くなるなら名前のある関数にして `.bind()` を使う。
- `match` の中に複数行のラムダを入れない（構文エラーになった）。
- 新しいファイルの頭には、そのファイルの役目を日本語で数行書く（今あるファイルと同じ書き方）。
- インデントはタブ（今あるファイルに合わせる）。
- 書いたら、そのファイルを `--check-only` で確かめる：`<console.exe> --headless --path prototypes/09_strategy --check-only --script res://scripts/editor/<ファイル>.gd`
  （オートロードの `Bridge` や `Audio` が「見つからない」と出るのは、この確かめ方の都合なので気にしなくてよい）
