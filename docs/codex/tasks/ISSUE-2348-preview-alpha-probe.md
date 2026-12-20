# #2348 編集プレビュー：透過候補用の有界メタデータ取得

[#228の担当・許可範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7799140396)。Dot 1番。起点 `f5bfc0c63e031f821c5e35854502e9fa9fa8b0c0`（#2381統合後）、枝 `dot/2348-preview-alpha-probe`。最初は新規仕様1枚だけを単独コミットする。

## 対象

- 新しい独立部品は、明示選択された正規WindowsローカルWebM候補と信頼済み既設ffprobe.exeを受け、既存の非同期OSパイプを担当workerからだけ使用する。既存Readerのパス・WebM先頭検証に揃え、別プロトコルや外部リンク、別形式、別OS、依存追加は許可しない。VP9透過の仮メタデータ判定は既存Sourceに委ねる。
- 合計8パケットの調査窓と両パイプ合計64 KiBを上限にし、2秒の調査期限を設ける。部分・異常・標準エラー・期限・取消の結果は採用しない。調査中もデコードや描画は開始しない。1回の明示選択内で1件のworker/子を所有し、子がいる間は新規起動しない。正常終了・失敗終了・終了未確認と、スレッド回収の完了は別扱い。退出を確認できなければ次回起動を保守停止する。
- 素材世代と同一の絶対パスを要求と結果で結び、前後の観測値を記録する。選択変更・失効・別パス・途中変化・不明な観測値は採用しない。更新時刻・サイズは素材版の証明にしない。これは透過画素の証明でもない。既存PNGの由来や素材版を確認できなければ、将来の編集画面の接続でも従来PNGを維持する。
- この変更はUIへ接続せず、既存Editor、PreviewCanvas、Canvas、Importer、Source、Reader、Queue、本編、保存、音声、形式や配布方法を変更しない。将来の呼出側は古いReaderの退出を確認してからこの部品と調整する。プローブとデコードの跨る同時実行は本変更では承認しない。

## 検証

- 旧／新で固定の候補・状態を対照。通常／起動失敗／出力・時間上限／両pipe／途中変更／明示取消／旧世代／他の所有者／退出未確認と再使用不可を検証する。Cloudは対照用の子状態と既存FFprobeの素材出力を区別し、実Windowsを置き換えない。
- Windowsの別実証は専有順のみ。成功でも実画面、PNG由来、物理音、本編速度を合格にしない。OS APIで退出確認できない場合は保守停止を報告する。

```scope
allow: docs/codex/tasks/ISSUE-2348-preview-alpha-probe.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_alpha_probe.gd
allow: prototypes/09_strategy/tests/editor_issue_2348_preview_alpha_probe.gd
allow: docs/codex/reports/2026-12-17_ISSUE-2348-preview-alpha-probe.md
```
