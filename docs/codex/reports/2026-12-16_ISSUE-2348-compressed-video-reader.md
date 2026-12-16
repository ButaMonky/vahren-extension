# 作業報告：ISSUE-2348 圧縮動画から読む独立部品

- 作業した人：Dot。
- 日付：2026-12-16 JST着手、2026-12-17 00:04 JST試験終了。
- ブランチ：`dot/2348-compressed-video-reader`（元：`prototypes-02-09`）。
- 起点：`6e11957ce689efb0ea22344c9d472e12f07f885f`。仕様：`docs/codex/tasks/ISSUE-2348-compressed-video-reader.md`。
- 作業した場所：Windowsの専用TEMP内の独立コピー。正本・他担当・既存作業コピーは未変更。
- 調整：#228 comment 7774830495。着手時のOPEN 35件・変更パス222行に許可4パスとの重複なし。
- プルリクエスト：独立レビュー待ち。コミット・送信・取り込みは未実施。

## 1. まとめ

元のローカルMP4を残したまま、指定位置からFFmpeg 1本でYUV420pのフレームを前向きに読む独立部品を作った。使う分を最大4枠（フルHDで論理画素データ約11.9MiB）に絞り、画像連番に変換して保存しない。現在のエディターやゲームではまだこの部品を呼ばない。

## 2. 仕様の項目ごとの結果

| 項目 | 結果 | 確認したこと |
|---|---|---|
| 元の圧縮映像・継続 | 確認 | 自作H.264 160×90・30fps・120秒。31秒から埋め込んだ番号930–934を値で照合。満杯中の増加なし、1枠空ければ同じ子が補充、入力SHA不変。 |
| 終端・取消・手放し | 確認 | 119.8秒から最後の6枚を受け取って正常EOF、満杯時の取消・再取消・再開、最後の所有参照を外したときの子終了を分けた。Windowsで記録した子5個は試験終了時に残留0。取消直後の旧子の物理的な停止時刻は未測定。 |
| 不正入力と部分データ | 確認 | URL、相対・ドット要素、代替ストリーム表記、奇数・過大寸法、負・無限の時刻は起動前に拒否。約400 MB相当の16384×16384は引数だけ。壊れた小型MP4は実デコーダー、部分データとstderrの上限境界は状態機械の合成対照。 |
| 無音・外部読込先 | 確認範囲あり | 実Dummy音声、正規な既存FFmpeg、入力のMOV/H.264固定、引数配列。使用FFmpegのhelpでMOVデマルチプレクサが `-enable_drefs` と `-use_absolute_path` に対応と確認し、両方0を指定。ネット形式・再解析点を拒否する入力条件を置くが、敵対的なファイルの全ケースを隔離する仕組みではない。 |
| 性能 | 独立受信のみ | 合成160×90でポンプ1呼び出しの最大観測値0.434ms。これは初回起動・初回表示・フルHDでの実効fpsではない。OS・FFmpeg内部、断片の一時割当、呼出側の保持、GPUは4枠の画素データ上限に含めない。 |

## 3. 変更したファイル

- `docs/codex/tasks/ISSUE-2348-compressed-video-reader.md`：明示承認された独立作業の仕様。
- `prototypes/09_strategy/scripts/strategy/cutscene_video_frame_reader.gd`：受信・組立・キュー・取消。
- `prototypes/09_strategy/tests/editor_issue_2348_video_frame_reader.gd`：専用の合成試験。
- `docs/codex/reports/2026-12-16_ISSUE-2348-compressed-video-reader.md`：本報告。

## 4. 新しい呼び出し口

| 関数 | 意味 |
|---|---|
| `open(source_path, start_seconds, output_size, executable)` | 検査した入力で1本の子を起動。出力寸法は偶数、最大1920×1080。既存FFmpegを指定し、発見・導入はしない。入力は初回限定1GiB・Windowsシステムドライブ。 |
| `pump()` / `take_frame()` | 非ブロッキングの受信を有界に進め、準備済み1枚を連番とサイズ・形式と共に渡す。連番は元のPTSではない。 |
| `cancel()` / `stats()` | 所有分を取りやめ／キュー・終了理由を照会。操作は単一所有スレッド。子のPIDを外部へ渡して操作させない。 |

Windowsの非ブロッキングパイプは空と短い読みで同じエラーになるため、返ったバイトを優先し、子の終了と残データが無いことを分けて確認する。自然EOFでもGodotの管理ハンドルを解放する。Godotの管理表で生存または終了を確認できる自分の子だけを対象とし、プロセス名などで探して終了させない。部品の論理上の同時所有は1セッション。GodotのWindows実装が呼ぶ TerminateProcess は非同期のため、取消直後に次のセッションを起動したとき旧子がすでに完全退出しているとは保証しない。本部品が返す診断は件数と一般化した失敗理由だけ。Godot 4.7.2のWindows実装はCreateProcessWが失敗した際にエンジンのローカルログへ素材・実行ファイルのパスを含むコマンドを出す場合があり、ローカル生ログを公開しないことと、パスがローカルログに出ないことは別。

## 5. 試験

Windows Godot 4.7.2・実AudioServer Dummy・隔離APPDATA/user://。コードのない対照2成功/1失敗（終了1、stderr 0）。初回候補は21成功だがstderr 14行で不合格。所有参照だけを外す追加対照は5成功/1失敗（終了1、stderr 8）。破棄時のメソッド呼出しをやめ、取得済みの自分の子だけを直接解放した後、専用試験27成功/0失敗（終了0、stderr 0、元SHA不変、素材の副生成なし、終了時に記録済みの子5個の残り0）。最終候補の `--check-only` も終了0・stderr 0。既存の統合試験は本変更では未実施（共通経路未変更）。

- 本試験の標準出力SHA-256：`ef874a9e1ed23ec5570ec27a8240d8f3d7248d3bfc22376342d9b72313062b54`。
- 既存機械検査は正式仕様書を全体保護として扱う。この1枚は担当記録の明示例外で、検査器を変更せずに4パスを別照合する。

## 6. 再現手順

1. 他のGodot試験と重ならないWindowsで新しいTEMPを確保する。`EX2348_TEST_ROOT` にその場所、`APPDATA` に配下の `appdata`、`LOCALAPPDATA` に別の配下、`EX2348_TEST_FFMPEG` に既存の正規FFmpeg実行ファイルを設定。
2. リポジトリに素材を入れず、次の合成入力だけをTEMPに作る。FFmpeg `N-125875-g5d4d3bdc61-20260731`。黒160×90・30fps・120秒の中央を900コマより前は赤、900–2699はライム、2700以後は青とし、左上に12個の番号ビットを白で描く。指定版で入力SHA-256は `cb1540d36cec9add31f78884c6884aba3c4ae3f77d019a36391f1d1ab50bf03e`。試験はこの自作既知入力に限定する。
3. 合成素材を `EX2348_TEST_SOURCE` にいれて、Godotコンソールを `--headless --audio-driver Dummy --path prototypes/09_strategy --script res://tests/editor_issue_2348_video_frame_reader.gd` で起動。実音、GUI、ゲームは立ち上げない。`-- --drop-only` は破棄の対照だけを再実行する。

番号付き素材を再生成するPowerShellの引数例（`$ffmpeg`、`$fixture` は上記の既存実行ファイルと未使用TEMPファイル）：

```powershell
$filter=@(
 'color=c=black:s=160x90:r=30:d=120',
 "drawbox=x=30:y=28:w=100:h=50:color=red:t=fill:enable='lt(n,900)'",
 "drawbox=x=30:y=28:w=100:h=50:color=lime:t=fill:enable='between(n,900,2699)'",
 "drawbox=x=30:y=28:w=100:h=50:color=blue:t=fill:enable='gte(n,2700)'"
)
for($bit=0;$bit -lt 12;$bit++){
 $x=8+12*$bit; $div=1 -shl $bit
 $filter+="drawbox=x=$($x):y=8:w=8:h=8:color=white:t=fill:enable='eq(mod(floor(n/$div),2),1)'"
}
& $ffmpeg -nostdin -hide_banner -loglevel error -filter_threads 1 -f lavfi -i ($filter -join ',') -f lavfi -i 'anullsrc=channel_layout=mono:sample_rate=48000' -t 120 -map 0:v:0 -map 1:a:0 -c:v libx264 -threads:v 1 -preset ultrafast -pix_fmt yuv420p -g 60 -keyint_min 60 -sc_threshold 0 -c:a aac -b:a 32k -movflags +faststart -n $fixture
```

## 7. 残ること

作品へのドロップ・参照・保存移設、再生時計とPTS/VFR、音声同期、GPUへのYUV受け渡しとエフェクト、複雑な長尺1080p映像の実効fps・初回・シーク・メモリを別の承認範囲で測る。今回の動画は低解像度の合成素材で、実製品の性能や対応コーデック・最大長は未確定。ファイル置換との競合、通常のFFmpeg設定外、別ドライブ、実機描画は未検証。製品からの配布・起動経路を追加する段階では権利とサンドボックスを別に確認する。

## 8. 判断

生YUVの順序だけを渡して、未測定の同期やタイムライン時刻に見せない。画素データのコピーと変換を避けたままGPUに渡す方式は、今後のゲーム内エフェクト付き試験で判断する。短尺の既存方式は変更しなかった。

## 9. 範囲外で気づいたこと

WindowsのGodot `execute_with_pipe` は個別の低優先度を指定しない。今回の小さい試験や先行の単純なFFmpegベンチから、エフェクト付きゲーム内での性能・安定性は判断できない。

## 10. コミット

独立レビューへの引き継ぎ時点では0件。コミット・push・PR・取り込みを行っていない。
