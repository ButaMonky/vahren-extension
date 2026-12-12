# 作業報告　#1516 演出の画像と短い動画の取り込み

- 担当 Codex、2026-12-12
- 起点 `ade12e741d5c1c539a6e09e68cc694c46659428f`、本線 `prototypes-02-09`
- 作業ブランチ `codex/1516-cutscene-image-video-formats`
- 作業場所 `C:/Users/Saito/.codex/worktrees/cutscene-media-drop/vahren-extension`
- 仕様書 `docs/codex/tasks/ISSUE-1516-cutscene-image-video-formats.md`
- PR は [作業Issue #1516](https://github.com/ButaMonky/vahren-extension/issues/1516) から参照

## 仕様と変更

| 項目 | 結果 |
|---|---|
| ドロップ | JPEG、WebP、BMP、TGA、SVGを元のファイルのまま立ち絵の帯にする。従来のPNGと動画との混在も可能。 |
| ファイル選択 | 既存の背景・立ち絵の素材選択に上記画像を加え、読み込めるものを適用する。立ち絵の動きJSONは従来の経路で選べる。 |
| 短い動画 | AVI・ASF/WMV・FLV・MPEG・MPEG-TS・3GPなどを、従来のGIF・動画と同じコマ送りへ取り込む。動画に音声がある場合は既存経路で取り込む。M4VはMP4コンテナーと映像ストリームの両方を扱う。 |
| 保存と配布 | 静止画は拡張子とバイト列を保持。動画の変換元や作業側の変換素材なしで配布先から章を再生できる。 |

演出編集の `cutscene_editor.gd`、素材検証の `cutscene_canvas.gd`、動画取り込みの `cutscene_media_import.gd`、受入試験の `editor_cutscene_media_drop.gd` を変更。既存の `Canvas.asset_problem` をドロップと素材選択で共用し、新しい公開関数の追加はなし。

## 確認

Godot 4.7.2 Windows、`--headless --audio-driver Dummy --path prototypes/09_strategy`。取り込み試験は `VAHREN_REQUIRE_MEDIA_IMPORT=1`。

| 確認 | 結果 |
|---|---|
| 混在ドロップ・下見・素材選択・移設後の画像ハッシュと動画コマ・既存素材回帰 | 76件合格 |
| 既存の画像ドロップ、素材差し替え、コマ送り | 19・15・33件合格 |
| 一時ファイルで M4V 両種、M1V、M2V、MXF、DV、RM、RMVB を実変換 | 8形式成功 |
| 変更スクリプトの構文、git diff --check | 成功 |
| 範囲検査 | NG 0 |
| 独立レビュー | ドロップ、素材選択、配布先の読込、動画の入力制約を照合 |

手操作で再確認する場合は、演出編集へJPGとAVIをドラッグし、再生位置を前後させて下見する。背景か立ち絵の素材を選び直し、作品を書き出して別の場所から開く。今回は物理マウスと別PCでの操作は未実施。

## 残り

音声単体の直接再生は #1515。PSDレイヤー、アニメーションWebP、長尺動画の直接再生は別作業。作品検査からの画像差し替えは従来のPNG対応。SVGはGodotで描画できる静止画として扱う。独立レビューで、静止画の同期読込は大きな画像を処理すると応答が遅くなる可能性が指摘された。

## コミット

- `b7152f57` 作業範囲の登録
- この報告を含む実装・試験コミット