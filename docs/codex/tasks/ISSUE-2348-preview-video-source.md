# ISSUE-2348：編集用透過動画の独立入力

- 担当 Dot 1、起点 `c09fb510cdee3b80e378b9a07a3d339a14d70f4d`、枝 `dot/2348-preview-video-source`、担当管理 [#228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7798071303)。先行 [#2377](https://github.com/ButaMonky/vahren-extension/pull/2377) を利用する。

```scope
allow: docs/codex/tasks/ISSUE-2348-preview-video-source.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_video_source.gd
allow: prototypes/09_strategy/tests/editor_issue_2348_preview_video_source.gd
allow: docs/codex/reports/2026-12-17_ISSUE-2348-preview-video-source.md
```

## 契約
1. 事前に取得したFFprobe結果（8コマ・UTF-8 64 KiB以内）、取得成否、前後で一致する素材サイズ・更新時刻、素材世代を受ける。この部品はprobeを起動しない。過去の世代、欠損や破損、矛盾を回復したことにせず従来側へ戻す。サイズ・更新時刻は誤用防止であり同一内容の証明ではない。
2. 既存のWindows正規ローカルのWebM・VP9、最初の（添付画像でない）映像、明示透過タグ1、偶数最大1920×1080、1 GiB以下が候補。コンテナ開始と、最初の実フレームに一致する映像開始を整数μsで確定し、合理的な時刻基準が不明なら候補にしない。正規経路、Doctype、ツール、実透過は既存Readerの検査が正とする。タグだけでは画素を確定しない。
3. キューは1体。世代、操作番号、キュー要求が同じで、元の時間上限と有理PTS、寸法・画素長・透過形式が正しい場合だけ呼出元へ貸す。返却してから表示側へ内容を通知し、古い画素と一般異常を今の操作に持ち越さない。表示待ち・時間待ちを行わない。終了は回収待ちを分離し、終了未確認時は再起動しない。
4. 停止位置と通常再生を分け、繰り返しと素材時刻の決定は上位責任。素材の開始と表示時刻を音・シーンへ流さない。既存の2枠・1MiB/pump・探索の上限を変えない。既存のEditor/PreviewCanvas/Canvas/Sample/MediaImport/Queue/Reader/VideoObjectと保存、効果、配布、音、ゲームは対象外。MP4・AVI・複数帯も対象外。

## 受入
- 不正値・正しい開始2種・到着の前後・古い世代/操作・貸出後再操作・取消・EOF・終了未確認を独立GDScriptで回帰する。既存合成素材とSHAを再利用し、実Windowsは別途、実素材フラグを確認する。先頭379ms、逆シーク、正常末尾、偽タグの画素0を確認する。実行しない環境で媒体成功とはしない。描画・音・ゲーム・長尺速度の合格は今回判定しない。
