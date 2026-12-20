# ISSUE-2245 筆桜の表示幅の別名除外

担当3、起点 c3b697346d4004be3ab8443afb92682f26237929。承認 #2245 comment-7881303433 / #228 comment-7881303584。

筆桜終段の厳密描画署名に、追加の resize 指定（正名・別名を含む）が無いことを加える。w/x の開始・上下限が明示された部品は従来表示を維持。既存のNative読込規則（別名の値0は正名を上書きしない）を変更しない。無指定の実配備の終了画素130と開始画素4070、別素材、HP・寸法・位置・透明度・寿命・配備を変更しない。実GPUで既存適用と除外の対照、専用素材なし回帰、既存ゼロ幅を確認する。

```scope
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/tests/check_issue_2245_hude_ground_width.gd
```
