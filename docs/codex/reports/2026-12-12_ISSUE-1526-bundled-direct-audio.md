# 作業報告　#1526 元の音声形式を配布プレーヤーで直接再生する

- 担当 Codex、2026-12-12
- 起点 `865cfe08ef4dc7676edea2376f8265f7b9d34237`、本線 `prototypes-02-09`
- 枝 `codex/1526-bundled-direct-audio`
- 作業場所 `C:/Users/Saito/.codex/worktrees/cutscene-media-drop/vahren-extension`
- 仕様書 `docs/codex/tasks/ISSUE-1526-bundled-direct-audio.md`
- PR と追加の試験記録は [作業Issue #1526](https://github.com/ButaMonky/vahren-extension/issues/1526) から参照

## 仕様と実装

| 項目 | 結果 |
|---|---|
| 演出・会話 | AAC、M4A（AAC・ALAC）、Ogg Opus、AIFF、CAF、WMA、AC-3系、WavPackなどを既存の素材選択・ドロップ・作品検査で扱う。Ogg Vorbisの再生は従来の経路。 |
| 直接再生 | Windows配布と同じプロジェクト内の絶対パスで、FFmpegの音声デコードを呼ぶ。標準出力のPCMはメモリへ渡し、元ファイルの拡張子と内容は保存・配布で維持する。 |
| 配布 | 固定した公式FFmpeg 9.1から、音声用の機能を絞ったWindows x86-64実行ファイルを生成する。既存の配布パッケージに元ソース、ライセンス、ビルド手順を同梱。 [FFmpeg配布案内](https://ffmpeg.org/legal.html) |
| 検査 | デコーダーの欠落は音源の破損と区別する。オーディオ入力をローカルの指定形式に限定し、形式・長さ・出力の終端を確認する。 |

追加形式は1ファイル10分・256 MiBまで。出力は48 kHzステレオPCM。初回再生と検査では同期でデコードする。作品ファイルに追加WAVを生成しない。開発環境の明示指定は `VAHREN_AUDIO_DECODER` の絶対パス。

## 試験

| 確認 | 結果 |
|---|---|
| Windows Godot 4.7.2・ヘッドレスDummyの専用試験 | 開発用デコーダーで94件合格。9種、Ogg Vorbis経路、選択とドロップ、移設先の原本SHA、下見と通常イベントのPCM、デコーダー欠落の区別。 |
| 既存の直接音声・壊れた演出音源 | 45・26件合格 |
| 配布同梱の配置 | Windows用デコーダーと対応ソースを配布と同じ処理で配置するCIを追加。合否はPRに記録。 |
| 実装の範囲・独立レビュー | 実装範囲NG 0。独立側の確認結果と修正はPRに記録。 |

今回の音源は作業用に合成。物理マウス・実聴・別PCは未実施。現行の Windows フォルダー ZIP を対象にする。

## コミット

- `0c30e730` 作業範囲登録
- `a04c5f9d` デコーダー欠落の診断範囲を追加
- この報告を含む実装・試験のコミット