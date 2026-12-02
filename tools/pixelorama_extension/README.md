# Pixelorama の拡張機能「迫真戦記：素材ライブラリへ書き出す」

Pixelorama（無料・MIT のドット絵ソフト）で描いたアニメを、このゲームの素材ライブラリへ直接書き出す拡張機能です。

## できること
- **ファイル › 迫真戦記へ書き出す…**
  - 書き出し先：`<素材ライブラリ>/<世界>/anims/<ID>/001.png, 002.png, …`
  - `library.json` の `anims` に、名前・コマの並び・fps・足元の点を書きます。
  - コマごとの表示時間が違うときは `durations_ms`、タグがあれば区切り（`tags`）として書きます。
  - ほかの中身（物・音など）はそのまま残します。
  - 設定（書き出し先・世界・ID・足元の点）は作品（.pxo）の中に残るので、次からは「書き出す」を押すだけです。
- **表示 › ひし形の格子と足元の点**：地図のマス（ひし形 32×16）と足元の点を、絵の上に重ねて表示します。

書き出したアニメは、エディターの「物を作る」タブの「ふだんの動き」で物に付けられます（旗が揺れる・火が燃える など）。

## 入れ方
1. `dist/VahrenExport.zip` を用意します（無ければ `python3 tools/pixelorama_extension/build.py` で作る）。
2. Pixelorama の **編集 › 設定 › 拡張機能** で「拡張機能を追加」を押し、`VahrenExport.zip` を選びます。
3. 一覧の「迫真戦記：素材ライブラリへ書き出す」を有効にします。

対応：Pixelorama 1.x（拡張機能 API の版 10、Godot 4.7）。

## 試験（作業用の環境）
Pixelorama のソースを用意し、`test/vahren_ext_test.gd` を自動で読み込む設定（project.godot の autoload）を足して、
`VX_ZIP=<zip> VX_OUT=<一時フォルダ> xvfb-run godot --path <Pixelorama>` で回します（14 件）。
