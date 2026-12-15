# #1645 分割した帯を別段で重ねる

第1段階。wave1226/vahren-extension、codex/1645-split-overlap、起点 prototypes-02-09 d598de75。範囲 e26c9576、b88725e5。実装・試験と画像は本報告と同じコミット。

## AviUtl2 2.1.21a と開発版

1px/コマで1段目の100～179を140で分割し、左をA、右をBとした。Cは同段220～259。専用デスクトップで実機にマウスとメニュー操作を送り、保存した frame・layer・focus を確認した。表示は0コマ始まり、終了を含む。実機30fps、開発版60fpsでコマ数を比較。

- 単独。#2197 の[追加実測](https://github.com/ButaMonky/vahren-extension/pull/2197#issuecomment-7721277660)と照合。Bを1段下へ運ぶ際、横−32、−40pxは100～139、−56pxは84～123。開発版も3通り一致。
- 複数。2段にD（140～179）を追加。CtrlでBとDを選んでからCtrlを離し、Bを左40px、1段下へ。実機はAが1段、Bが2段、Dが3段、すべて100～139。Cは元のまま。開発版も同じ。以下は開発版のドラッグ中と確定後。実機の画像一致は未確認。

![3段で重ねた開発版](images/issue-1645-split-overlap.png)

## 変更

- cutscene_lane_drop.gd と cutscene_key_tools.gd は通常の分割片を別段の障害物から外す。同段の衝突と、クリッピング土台の共通参照は引き続き保護。
- cutscene_editor.gd は本体を動かすときだけ新規 cutscene_split_drag.gd の prepare を使用。移動側と固定側で時間が重なるときに限り移動側の再生用グループを分離する。接点のみでは分けず、両方とも選択中の片は同じグループに保つ。clip_bases は保護対象を返す。#1512 の共通移動と検証は変更なし。
- 独立レビューでランダム補間に使うIDも変わる指摘。元のIDを移動側の任意項目 motion_origin_id に保持し cutscene_motion.gd の sample で使用。再レビューで解消。既存関数の引数変更なし。
- 再生用グループの分離はUndoで戻る。後から離すだけでは自動で再結合しない。クリッピングの共通土台の別段重ねは未対応。端の伸縮や時間の数値入力には広げていない。

## 検証

Godot 4.7.2、無音・隔離、作者の手操作なし。editor_issue_1645_split_overlap は初回23、補間検査追加後29項目。音声の前後どちらを移しても読み出し位置とランダム音量を維持し、2本の再生IDが別になることをサンプル値で確認。実音は未確認。単独・複数で元に戻す／やり直す操作も確認した。

editor_issue_1645_split_drop 140、editor_issue_1645_same_lane_drop 87、editor_issue_1645_multi_lane_drop 51、check_cutscene_motion 2772、check_issue_1158_group_drag 17。重複を除き計3096項目成功。
