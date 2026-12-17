# 作業報告：#2348 編集用透過動画の独立入力

- 担当：Dot 1。2026-12-17 JST。
- ブランチ：`dot/2348-preview-video-source`（`prototypes-02-09` の `c09fb510cdee3b80e378b9a07a3d339a14d70f4d` から独立したCloudの作業コピー）。
- 仕様：`docs/codex/tasks/ISSUE-2348-preview-video-source.md`。管理 [#228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7798071303)。先行 [#2377](https://github.com/ButaMonky/vahren-extension/pull/2377)。
- PR：未作成。独立査読、正式なWindows実媒体と公開枠を待つ。

## 1. まとめ
調査結果だけでは候補とし、VP9 WebMの透過フレームを既存の先読み部品から受け取ったときだけ画素を貸す独立部品を作った。素材選択を調査完了より先に知らせることで、次の素材を調査中でも以前の結果や画素に戻さない。既存の描画・音・エディター・ゲーム・取込/保存には接続していない。

## 2. 仕様別結果
| 内容 | 結果 | 根拠 |
|---|---|---|
| メタデータ上限、実先頭・候補・偽透過 | 独立部品で確認 | 既存Queueから来た元PTS・画素サイズを確認後に限り貸す。Cloud実透過と偽タグで分離を確認 |
| 未着中の素材差し替え、通常・停止・EOF・退出未確認 | 独立部品で確認 | 旧要求を自己の画面へ流さず、貸出票は毎回返す。退出未確認を一般エラーの後にも別に通知 |
| 先読み枠・探索・実プロセス・既存挙動 | 既存実装無変更 | #2377のCloud正式65件を実行。先読み側の既定のまま。Windows実機は今期未検証 |
| Windowsにおける正式接続、プレビュー、実音・ゲーム性能 | 未確認または対象外 | 部品段階。クラウドの別OSを本番の検証に数えない |

## 3. ファイルと呼出し方
- 仕様と本報告のほか、新しい `scripts/strategy/cutscene_preview_video_source.gd` と `tests/editor_issue_2348_preview_video_source.gd` のみ。
- `begin_source(epoch)` が先に旧候補を無効化し、`adopt(epoch, path, executable, evidence)` は今の世代の調査結果だけを受ける。コピーしたJSONは8コマ・64 KiBまで。開始時刻の別々の元値を整数μsで確定できない場合は採用しない。内容同一性・パス上の安全確認はこのメタデータだけでは証明しない。実読込は既存Readerの条件に従う。
- `request(epoch, intent, media_us, preroll_us, still)` / `stop` は明示操作ごと。通常tickは `poll(media_us, consume)` だけを呼ぶ。貸出コールバックでは作業用への即時転送だけを行い、画素を保存せず、表示は `poll` が同世代で確定イベントを返した場合に限る。時刻は上位編集や音の時計を変更しない。
- `close()` 後、既存の待ちを同期で呼ばず、所有者は `reclaim()` が成功するまで参照を保持する。その間に新しい部品を作って所有制限を回避しない。

## 4. 試験
- Godot 4.7.2 Cloud、専用の小さいプロジェクトで `--headless --audio-driver Dummy --check-only` が通過。回帰は `--script res://tests/editor_issue_2348_preview_video_source.gd`。
- RED：部品未存在1件。初版では、次の候補を宣言する前後に古い調査が来る反例と、普通の失敗に続く退出未確認の通知、2件が落ちることを確認。GREEN：正式コード43/43、`windows_media:false`（Windows未貸与）。
- 独立したLinux側の実媒体対照は56/56、`linux_private_media:true`。既設FFmpeg 7.1.6と既存の試作上のOS限定読取ルートを再利用。Source/Queue本体同一、ReaderのOS・試験専用パスだけを隔離先で置換した。実透過先頭379ms、後方/逆シーク、EOF、偽タグの画素なし。Windowsで同じ結果になるという意味ではない。
- 使用素材：既存の自作マルチキー SHA-256 `bbdf9857dc35ce0df873103e74cf7589ccaed1b0f21b9e03fb22d845777b2671`、既存偽透過タグ SHA-256 `8ffc1c98fc038e7d0a5d66ec8ccef17d77d01382c7b40108c5f909121ccc7910`。前調査（既設FFprobe / FFmpeg）ではコンテナ先頭120msと動画先頭379ms、真の最初の透過画素576,000バイトに対して、偽タグは画素0・非零終了。調査用素材をリポジトリに追加していない。
- 既存 #2377 のCloud対照は65/65（実Windows媒体は環境が異なるためSKIP）。 `git diff --check`、正確4新規パスを照合。機械検査は正式仕様1枚を全体の保護例外として別コミットにし、その後の3パスで検査した。保護規則・検査コードは変更しない。

## 5. 次
同じ既存フィクスチャを使い、正式版のWindowsで `windows_media:true` と物理プロセス0を確かめる。現行UIの結線は別の許可と担当調整を経て、最初の画素・連続中の欠落・既存表示への戻り方を実画面で確認する。音同期、長尺GPU負荷、新しい入力形式は別。

## 6. コミット
- `65024f22`：新規仕様だけ。続く実装コミットで独立部品、対照、作業報告を追加。
