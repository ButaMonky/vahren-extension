# 作業報告　#1522 PSD・PSBのレイヤー読込

- 担当 Codex、2026-12-12
- 起点 `95a434b25c10a2ea793a47abd25a0610d7ead801`、本線 `prototypes-02-09`
- 枝 `codex/1522-layered-psd-reader`
- 作業場所 `C:/Users/Saito/.codex/worktrees/cutscene-media-drop/vahren-extension`
- 仕様書 `docs/codex/tasks/ISSUE-1522-layered-psd-reader.md`
- PR は [作業Issue #1522](https://github.com/ButaMonky/vahren-extension/issues/1522) から参照

## 仕様と実装

`cutscene_psd_reader.gd` の `read(path)` はPSD・PSBのRGB 8ビット書類から、文書サイズと奥から手前に並ぶレイヤー記録を返す。各記録にはRGBA画像、矩形、名前、表示状態、不透明度、合成キー、グループ境界、同階層のクリッピング元番号を保持する。追加の実行ファイルやライブラリを同梱する必要はない。RAW・PackBits・ZIP・8ビットZIP予測を扱う。表示用に合成された末尾のプレビューは使わない。 [Adobe Photoshop形式仕様](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/)

## 確認

| 確認 | 結果 |
|---|---|
| Windows Godot 4.7.2 ヘッドレス・Dummyの専用試験 | 32件合格。PSD・PSB両方の4圧縮、RGBAの画素、Unicode名、奇数長タグ、PSBの64ビットタグ、 符号付き座標、グループ内クリップ、途中切断を確認。 |
| 独立したPSD書き出し経路 | 一時フォルダーの psd-tools 1.11 で生成したPSDを読込。日本語レイヤー名、グループ、クリッピング元、左にはみ出した矩形、半透明のアルファ実値を照合。ライブラリは試験専用。 |
| 変更スクリプトの構文・範囲 | 成功。実装範囲 NG 0。 |
| 独立レビュー | PSBの追加タグ、奇数長パディング、空矩形、メタデータの上限の指摘に対応し、再確認済み。 |

## 残り

演出画面のドロップとタイムラインへの配置、グループ合成と動くクリッピングへの接続は後続で実装する。調整レイヤー、効果、ピクセルマスクの合成は今回扱わない。Unicode名を持たない古い書類のMacRoman文字は未対応。入力128 MiB、展開レイヤー合計128 MiB、最大辺8192、最大512件。

## コミット

- `559c2301` 作業範囲の登録
- この報告を含む実装・試験コミット