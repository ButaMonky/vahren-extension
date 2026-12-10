# #868 衝撃波（輪が広がりながら後ろの絵をゆがめる）

- 担当：Claude ／ 起点：claude/cutscene-filters-light（PR #902 の上）／ ブランチ：claude/cutscene-shockwave
- この段は演出の部品（`cutscene_filters.gd`）まで。戦闘の技から呼ぶ所は別に繋ぐ。

## 足したもの（シェーダー `cutscene_filter_displace.gdshader`）
| type | 呼び名 | 項目 |
|---|---|---|
| shockwave | 衝撃波（AE：Shockwave） | center_x/y（%）・radius（px、キーで広げる）・width（輪の太さ px）・strength（ずらす px、正で外へ押す・負で内へ引く）・blur（輪の断面：0 で山形〜100 でなだらか）・chroma（色ずれ px）・brightness（輪を光らせる）・falloff（広がるほど弱く） |
| displacement_map | ディスプレイスメントマップ | mode（gradient＝明るさの傾きでずらす・luma＝明るさそのもので AE と同じ）・amount_x/y・filters（ずらしの元を作る別の手順。matte と同じ入れ子） |

- AE の定番の作り方（ぼかした輪をディスプレイスメントの元にする）は displacement_map の中に「塗り→ワイプ→極座標→ぼかし」を入れれば同じことができる。よく使う形は shockwave の1つにまとめた。
- 余白：広がる物が無いフィルタだけなら余白を付けない（元の絵と同じ大きさ）ように直した（前は常に 2px 付いていた）。

## 見本（時間を変えた4コマ：0.1・0.3・0.5・0.7 秒。広がりながら弱まり、色ずれと光る輪つき）
![衝撃波](images/2026-12-05_issue-868-shockwave-frames.png)

## 試験
- 新規 `tests/cutscene_filters_shockwave.gd`（画面あり）：14/0。強さ 0 で元のまま、輪の中だけずれる・内側と外側は変わらない、線が外へ押し出される、色ずれ 0 で3色同じ・色ずれで赤と青がずれる、明るさで光る、キーで輪が外へ移る、ディスプレイスメント（50% でずれない・白で 10px・傾きモードで平らならずれない）、検査2種。
- 第1段 28/0・第2段 27/0・第3段 24/0（変わらず）。

## 残り
- 戦闘の技（大技の着弾）から呼ぶ：戦闘の画面の上に画面全体のフィルタとしてかける所を作る（gimmick_view の層）。
- 演出の帯への繋ぎ込みは TASK-118／120（フィルタオブジェクト＝その段より奥の絵全部にかける）。
