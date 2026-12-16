# ISSUE-2349 表示範囲だけのPCM WAV波形ピーク

- 対象: [#2349](https://github.com/ButaMonky/vahren-extension/issues/2349)、カットシーンエディター向けの独立部品。
- 起点: `prototypes-02-09` の `6e11957ce689efb0ea22344c9d472e12f07f885f`。担当: Dot音声、枝: `dot/2349-visible-wav-waveform`。
- 作者23:49 JSTの明示承認。担当・保護仕様書の新規1枚の承認記録: [#228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7774830495)。既存の仕様書・合格試験は変更しない。

## 1. 目的
PCM WAVの長さにかかわらず、渡された表示区間のフレームだけを読み、表示列ごとの符号付き最小・最大値を返す。帯の生成、タイムラインへの接続、描画、スレッド、永続キャッシュ、既存波形、MP3・他形式、再生・保存・Nativeへの接続は対象外。入力ファイルは読み取り専用。

## 2. 受け入れ条件
- A-1: `read_peaks(path: String, first_frame: int, end_frame: int, columns: int) -> PeakResult`。区間は先頭を含み終端を含まない。両端を `[0, frame_count]` へ切り詰め、空・逆順・範囲外は成功・空配列・PCM読み0。両端が負でも範囲外データには触れない。高さの解釈を固定せず、値は正規化前の signed PCM16。
- A-2: 対応はリトルエンディアン `RIFF/WAVE`、`fmt ` タグ1、16-bit、1ch/2ch。基本16バイトまたは拡張長0を明示した18バイトの書式。列数を `N = min(columns, 区間フレーム数)` とし、相対境界は `floor(i * フレーム数 / N)`。ステレオは左右両方を極値の対象とし、平均は取らない。PCM全体を一度読んで同じ範囲だけ集計する対照と一致。
- A-3: 壊れたRIFF・短いヘッダー・範囲を越えるチャンク・欠損/重複した必須チャンク・不正な整列と宣言値・途中読みをエラーとして返し、部分結果を公開しない。未対応形式もエラー。未知チャンクはヘッダーのみ読み、奇数長のパディングを含めて飛ばす。最大128チャンクのみ走査し、`data` ヘッダーを認識する前後でもPCM本体を走査しない。RIFF宣言範囲外のファイル末尾は対象にしない。
- A-4: 1回の要求は列1〜2,048、切り詰め後の最大262,144フレーム。超過要求はエラー・PCM読み0。PCMの1回の読み取りは最大4,096フレーム（ステレオ16,384バイト）。PCMを一時配列に全量保持しない。結果は `minima` と `maxima` の各 `PackedInt32Array` 最大2,048要素。読み取り実績として `header_bytes_read`、`pcm_bytes_read`、`largest_pcm_read` を返す（`get_buffer` が実際に返したバイト、物理I/OやOS先読みではない）。
- A-5: 結果は `error`（Godotの `Error`）、両配列、`sample_rate`、`channels`、`frame_count`、切り詰めた `first_frame`／`end_frame`、A-4の計数を持つ。エラー時の配列は空。ファイル・再生・作品・Undoに副作用なし。

## 3. 触ってよいファイル
```scope
allow: docs/codex/tasks/ISSUE-2349-visible-wav-waveform.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_visible_wav_waveform.gd
allow: prototypes/09_strategy/tests/editor_issue_2349_visible_wav_waveform.gd
allow: docs/codex/reports/2026-12-16_ISSUE-2349-visible-wav-waveform.md
```

## 4. 確認の手順
1. Windows Godot 4.7.2を `--headless --audio-driver Dummy` で専用 `user://` に起動し、合成WAVだけを使う専用試験を修正前に不合格、候補で合格と確認する。負・正の全幅、モノラルとステレオ、先頭・中間・末尾、空・区間外、異常ヘッダー・形式、最大幅・最大読取ブロック・範囲上限を確認する。
2. 長い合成WAVの窓と、全PCM読み対照を比較し、実際に返ったバイトを記録する。候補と試験の `--check-only`、改変しない `tools/check_scope.py`、差分の空白と4パス完全一致、独立レビューを行う。
3. スコープ検査の全体禁止が今回明示承認済み新規仕様1枚をNGにする場合は検査器を変更しない。NGを記録し、同1枚以外の保護対象の変更0と新規4パス完全一致を別に確認する。調査結果を製品表示やAviUtl2の速度として扱わない。
