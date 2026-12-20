# ISSUE-2245 筆桜の終段の表示幅

担当3番。起点 0c84b76ff0443a4f513978321c902e112f2cc6cb。管理承認 #2245 comment-7881131494 / #228 comment-7881131716。

元の参照名 hk_b_hude_a#b_hude_a_nt4 で輪郭と接地、厳密な原作描画印、明示幅下限なしの終段だけ、原作の局所実行で確認した4ピクセルを描画幅の下限とする。正の描画高さがない行、明示下限、誤参照、誤型、他の演出は変更しない。ネイティブ登録後の描画用データだけを変更し、必ずもとの値で影・位置・高さ・透明度・寿命・当たり・HP・発火を処理する。Native、素材、配備、セーブに変更なし。
通常発動2距離からの実GPUで開始4,070画素不変、終段最後0→130画素、素材なし20条件と既存ゼロ、RU、Omochi、Devour、Stone回帰。原作の既定値と幅は局所実行で、原作全ゲームや実GPUとの画素同一は要件外。

```scope
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_2245_hude_ground_width.gd
```
