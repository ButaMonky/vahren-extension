# #2348：証拠付きの透過停止プレビュー終端

- 管理承認：#228 `c7813339830`。起点 `2d8f526ac2d1020692eab582bbfbd2a0aee72e41`。枝 `dot/2348-preview-alpha-verified-tail`。編集画面には配線しない。
- Readerの `eof` は所有子のexit／パケット境界を示す。退出0と境界が揃っても実欠落16/24は正常な素材終端を証明しない。旧入口・通常再生・Reader・Source・既定OFFは維持する。
- 新しい停止α要求だけ。検証済みの同じ読み取り開口の所有者が、事前に閉じた素材版・世代・帯・操作番号と、元PTSの順序・time base・読取り開始点・終端を提供する。パス・サイズ・更新時刻・容器の長さ・今回のデコーダexit単独を証拠にしない。現Readerは同じ開口を引き受ける入口がなく、現画面に供給者を入れない。代役で契約だけを試験する。
- 既存探索上限以下の有限列をスナップショットし、完成した各NUTパケットを元時刻の期待順と照合する。欠落・重複・非単調・時刻基準差後に間の誤った絵を貸し出さない。通常の直前・直後は厳密にP≤T<S。
- 終端の絵は、同じ版と要求、確認済み所有子退出、境界上で逐次受領を全て完了、正常終了、同じ候補画素の場合のみ。厳密に P≤T<min(証明済み素材終端, この版・帯の編集上の終端)。架空の次PTSは付けず、warmには供給しない。証拠が無ければ、旧EOFの終端絵へフォールバックしない。
- 250msの論理期限、透過二枠、旧所有の退出未確認で新規を開かないことを保持。照合は待ちやI/Oなし、公開前・引渡し後に再照合する。取消・世代変更は古い貸出を奪わず、確定だけを拒否。
- Windows／N1／署名・素材管理・実画面・音・保存・配布・I420・既存合格試験は変更しない。今回の検証は独立Cloudの代役と既存回帰。端の切断物理原票は別のLinux実NUTであり、Windows/製品完成とは区別する。

## scope
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_video_alpha_tail_guard.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_video_preview_queue.gd
allow: prototypes/09_strategy/tests/editor_issue_2348_preview_alpha_verified_tail.gd
allow: docs/codex/reports/2026-12-18_ISSUE-2348-preview-alpha-verified-tail.md
```
本仕様新規1枚のみの先行コミットは管理承認 #228 `c7813339830` に従う。

## 確認
1. 同じ正式試験を先に追加。旧/OFF・実到達24と正規境界の切断16、途中欠落・分数・トリム、違う世代/帯/意図、退出不明・取消・期限・返却を判別する。
2. Guardと明示入口のみを追加し、同じ正式試験を実行する。通常Queue、Source、warmの既存試験を別に確認する。
3. 仕様1枚先行・残り4ファイル、範囲検査と生stdout/stderr/OSを記録し独立レビューを依頼する。
