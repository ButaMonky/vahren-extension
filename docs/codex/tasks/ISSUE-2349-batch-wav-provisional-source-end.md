# #2349 編集中の2本の外部PCM16 WAVの確定時、音源長を二度読まない

- 担当: Dot 2番。起点: `prototypes-02-09` の `82cae8d217f790de76548cb0b20738622e0d18d3`。
- [#228 限定担当・4ファイル承認](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7827355779)。作業枝: `dot/2349-batch-wav-provisional-source-end`。
- この仕様1枚を先行する。公開済み単体初回表示・単体一読と、未統合の[#92 初回再生](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7818389135)を分ける。

## B1. 対象と不変条件
通常のTimelineドロップで、異なる外部ファイルの直接WAVを2本一緒に置く場合だけ。現行検査を通過したRIFF/WAVEの44バイト通常ヘッダー、little-endian PCM16、mono/stereoに限る。入場確認は既存Readerの空範囲（PCM0）を使い、元の検査で確定した秒数と一致する場合だけ、同一Editorの同期commit中に出す仮の長さ照会を省く。容量・合計600秒、既存エラーの順序、他形式・JUNK・RF64・PCM8/24・画像/動画・変換・同じ素材・単品・プロジェクト内素材の従来経路は不変。キャンセルと終了は従来の所有と検査を通す。

## B2. 確定表示・履歴・再生
仮の値・押せる古い終端を作らず、選んだ新しい帯のケースだけ暫定欄を無効にする。現行のCanvas再読込のあと、同じ同期commitの既存経路で実物を一度確認して秒数・終端ボタンを確定する。古いキャッシュ/音源の値を流用せず、PCMの追加保持・フォーマットやデコーダー・波形計算と表示・再生/同期/クリック待ち・保存・容量検査は変更しない。帯のID・位置・長さ・順番・選択・一件の履歴とUndo/Redoを保つ。別ID、通常外、同期observerで元順が必要な場合は変更を採択しない。

## B3. 試験と正式順
先に旧の同一の通常Board/Timeline入力で自作2秒・120秒の両順を実測し、選べた帯に2回のcoldな既存WAV loader（読込前Canvasの参照なし、読込後の別AudioStreamWAV ID）がなければ修正を適用しない。同じ試験で新の各1回、JUNK混在の旧経路、終端・Undo/Redo・停止・素材のSHA、既存回帰を確認する。ここでのcoldはCanvasの素材キャッシュであって物理ディスクやOSキャッシュの状態ではない。入力／worker／同期commit／設定欄の計測を分け、波形が画面に出る時間や実音は結論にしない。標準テストrunnerの無引数入口を通し、別の専用Headlessで測る場合は実exitと生診断を記録する。
#92全Editorハンク、#1477/#1514の実公開差分、#2348元MP4と動画音声分離を戻す作業を照合し、共有ファイルの順序/非交差を確認するまで製品差は編集枝へ入れない。既存試験、Canvas、AudioNative、Reader、Godot設定、Windowsの環境に手を加えない。正式旧新、範囲検査、独立レビュー、最新CI後のみ提出の判断とする。

```scope
allow: docs/codex/tasks/ISSUE-2349-batch-wav-provisional-source-end.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_2349_batch_wav_provisional_source_end.gd
allow: docs/codex/reports/2026-12-18_ISSUE-2349-batch-wav-provisional-source-end.md
```
