# ISSUE-2348：独立先読みキューの透過キーフレーム探索

- 限定担当：Dot 1番。作者の 15:02 自動進行指示に基づく追補記録は [#228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7797480589)。先行の隔離候補 `f6d05e42182cfd1f593bfca3d5d306707acf6881` は未公開、作業枝 `dot/2348-preview-alpha-keyframe-seek`。新仕様の個別例外はこの1枚のみを最初に独立コミット。

```scope
allow: docs/codex/tasks/ISSUE-2348-preview-alpha-keyframe-seek.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_video_frame_reader.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_video_preview_queue.gd
allow: prototypes/09_strategy/tests/editor_issue_2348_preview_frame_queue.gd
allow: docs/codex/reports/2026-12-17_ISSUE-2348-preview-frame-queue.md
```

## 不具合と契約

1. Windowsの既設FFmpegでは旧入口と先行キューで同じ379msの最初のコマを失い、411msから始まる。複数キーフレームのCloud対照でも中間545/801ms直前に必要な502/730msが消える。元の時刻範囲を緩めず、既存Readerの `open` / `pump` / `open_alpha_webm` の既定は保持する。
2. 新キューだけが透過専用の `open_alpha_webm_keyframe` を選択し、既存の `V0+P−F` の入力シークでFFmpegのaccurate trimを無効にする。既存の正規ローカルパス・FFmpeg固定条件・VP9α・NUT・透過検査・サイズ/元PTS/time base・終了確認・通常H.264のI420を変えない。
3. 通常再生は `V0+P` 未満の元PTSを公開前に捨て、停止は `V0+T` 以下の最後の画素を、次の画素の到達か正常EOFで確定する。整数µsの比較は公開上限には切り上げ、開始下限には切り捨てを使用し、元の有理PTSは維持する。実際の最後の画素を返し切る前にEOFとしない。確認できない側は誤った位置を表示しない。
4. 透過2枠、通常4枠、1回1MiBは維持する。予定より早いキーフレームから探す仕事は、画素を読む前に残り上限を確保し、探索120枚、512MiBの提示前画素計上、有効探索3秒で打ち切る。貸出の返却を待つ時間は新しい探索時間に含めない。上限超過は途中の画素を表示しない専用失敗 `seek_budget`。中断と旧世代、透過終了未確認時の両形式の起動禁止は維持する。上限はFFmpeg実プロセス/GPU全メモリやディスク読出し量を表さない。
5. 既存の原本回帰に加え、同じWindows・既設FFmpeg・透過・音声先行の短い旧例、途中に別キーがあるVFR、通常I420、低上限/中断/貸出中/末尾を対照。合格の時刻と画素SHAを旧試験から緩めない。Linux私有試作とWindows正式の結果を分離する。Canvas/Editor/Sample/MediaImport・EX画面/ゲームへの接続・発行・保存/音声・新規依存/配布変更は対象外。
