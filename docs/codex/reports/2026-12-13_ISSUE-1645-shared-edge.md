# #1645 隣り合う帯の境界と時間表示

#1563 第1段階。wave1226、codex/1645-shared-edge、開始df1ad485、仕様7cb17437。

![到着の終了と出発の開始を4秒から2.5秒に移動中](images/issue-1645-shared-edge.png)

## 操作と照合範囲

AviUtl2 2.1.21a の実機メニュー調査.csvで空白・時間目盛・横倍率とも隣接移動と区間変更時の時間表示にチェックあり。同梱説明書でグループの同位置の端の連動を確認。[操作解説](https://vip-jikkyo.net/aviutl2-initial-settings) の [オン](https://vip-jikkyo.net/wp-content/uploads/aviutl2_05/aviutl62.mp4) と [オフ](https://vip-jikkyo.net/wp-content/uploads/aviutl2_05/aviutl63.mp4) の映像で外側の端の固定、境界と隙間の変化を照合。手元の実機でのグループ連鎖、鍵、限界位置、時刻表示の寸法と位置は未照合。

1. 同じ段の接する2本の端をドラッグ。つかんだ側に合わせて境界の時刻と長さを表示。外端を維持し、離すと一度の履歴で確定。離れた帯には連動しない。
2. 右クリック → オプション → 開始終了点移動時に隣接オブジェクトを移動を外す。左の帯の右端を左へ動かすと隙間ができる。オブジェクトの区間変更時に時間を表示で時間表示だけを切り替えられる。
3. 隣の帯に同じ開始位置のグループがある場合はその端も連動。動く端同士を吸着先から除き、キーや鍵の制限を共有。

## 検証

Godot 4.7.2 別デスクトップ・無音。専用試験は1920×1080と1366×768。マウスはウィンドウ入力、設定はメニューの項目シグナル。独立レビューでキーの起点が確定時に変わる経路を指摘され、帯と展開行の予告にも確定時と同じ計算を適用し再レビュー。時間表示を加えた後に既存描画試験1件失敗。連動行を避けて表示するようにし、条件を変えずに合格。

|試験|合格|
|---|---:|
|editor_issue_1645_shared_edge|46|
|editor_issue_1623_group_trim|19|
|editor_issue_1645_layer_snap|48|
|editor_issue_1645_group_click|50|
|editor_cutscene_band_drag_escape|8|
|editor_cutscene_band_marker_snap|27|
|editor_issue_1645_blank_menu|30|

計228件合格。
