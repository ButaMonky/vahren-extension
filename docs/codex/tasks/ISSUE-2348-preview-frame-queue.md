# ISSUE-2348：プレビュー接続前の独立動画先読みキュー

- 承認：作者 2026-12-17 15:01:39 JST、#228 comment 7796832642。担当：Dot 1番。
- 起点：`788497b87d395f41359c227167db33eac5665e73`（`prototypes-02-09`）。作業枝：`dot/2348-preview-frame-queue`。前提 #2351/#2354/#2363。
- 作者の個別例外は新規仕様書1枚だけ。先に仕様書だけを独立コミットする。既存仕様書と範囲検査器は変更しない。

```scope
allow: docs/codex/tasks/ISSUE-2348-preview-frame-queue.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_video_frame_reader.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_video_preview_queue.gd
allow: prototypes/09_strategy/tests/editor_issue_2348_preview_frame_queue.gd
allow: docs/codex/reports/2026-12-17_ISSUE-2348-preview-frame-queue.md
```

## 契約

1. 製品画面にはまだ接続しない。既存Readerの `open` / `open_alpha_webm` / `pump` と保護は維持し、所有者だけが呼ぶ別API `pump_with_slot_limit(limit)` を追加。指定値は0〜従来上限のみ。0では読み取り中のstdout/stderrを消費しないが、停止中は既存の終了確認を継続する。既存の1回1MiB、64KiB、小片の回数と時間・stderr・ファイル条件は不変。
2. 新キューはReaderとFFmpegを専用1スレッドだけで所有。組立中・Reader内・引き渡し待ち・利用側の貸出を同じ論理画素枠に数え、透過2枠、通常4枠。返却は同じ貸出の番号だけ認める。画素を深くコピーしない。呼出側が貸出を解放した後に画素を持ち続ける使い方は禁止。利用側の呼出しで読み取りや子停止を同期で待たない。
3. 停止、ソース変更、逆シークの要求番号を区別し、旧結果を公開しない。正規Windowsの既設FFmpeg 1本、素材・解像度・形式・引数の防護はReaderで検証。通常H.264はI420・番号だけ、既存の不透明取消は物理退出待ちを約束しない。透過はPTSと有理time base、実YUVA、従来世代。所有していた透過子の実退出確認がない間、同じ独立キューで通常・透過とも新規起動しない。旧診断・終了コードは新しい停止要求と分離し、物理退出未確認は停止完了にしない。入力相対は `V0+P−F`、停止位置は整数us `V0+T` 以下の最新PTSを隣接コマまたは正常EOFで確定して1回返す。元の分数PTSは保持し、整数µsの表示可能時刻は切り上げ、上限を越す積は整数の上限へ飽和する。途中の画素を公開しない。EOFの確認と貸出完了は別。
4. 共有Canvas/Editor/Sample/MediaImport、既存の短尺素材と設定、保存・ゲーム本編・配布・音声・描画・依存追加は範囲外。既存EXプレビューへの接続・#1477との順・実GPU/音声同期は別承認。

## 受入

- 既存Readerの2種の専用試験は変更せず別実行。追加試験は、透明2枠/通常4枠・過剰貸出、0枠、停止/逆・旧世代・EOF・空/破損を区別。Windows Godot 4.7.2 headless/Dummy・私有作業場所・既設FFmpegで、音声先行のVP9α VFRと通常H.264 Bフレームを自作素材で確認。正規パスと子の解放を維持。Windows未実施・環境不成立は合格に含めない。
- 30fps/60fpsの性能ゲートは同じ素材・同一条件で予定PTS、長い連続欠落、初枚/シーク、CPU/GPU最大メモリ、A/V差を計測して判断。独立の読み取り試験・Cloudの試作をEX/ゲームの再生や実機の速度合格とはみなさない。
