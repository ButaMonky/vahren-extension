# 報告：Issue #837 配置区域を木や岩の上に引いても注意が出ない

- 担当：Claude
- ブランチ：claude/deploy-zone-blocked（prototypes-02-09 の上）

## したこと
- `tool_deploy.gd`（配置区域の道具）
  - 区域の設定の欄に「通れないマス：5（全 20 マス）。部隊はそこを避けて並びます」を出す。無ければ「なし」、全部なら「並べられません」。数があるときは赤い字。
  - 地図の上で、選んでいる区域（引いている途中の四角も）の中の通れないマスに、赤い斜線を引く。真上の図・斜めの図・二画面のどちらでも。
  - 「通れないマス」は、部隊の配置と同じ決まり（`BattleMap._open`）で数える。通れない物・自動で置かれた物・通れない地形（溶岩・深い川など）・空白が入る。浅い水のように歩いて入れる所は入らない。
- `map_check.gd`（地図の検査）：区域の中に通れないマスが一部ある時、注意（warn）`deploy_partly_blocked` を出す（そのマスつき）。全部通れない時のエラー `deploy_blocked` はこれまでどおり。保存の時の検査にも出る。

## 試験
- `tests/editor_deploy_blocked.gd`（新規、画面あり）5/5。
  - 家（2×2）と溶岩を置いて区域を引き、設定の欄の数・地図の検査の注意・赤い斜線の画素・溶岩を戻した後の数を確かめた。
- これまでの試験（すべて成功）
  - `editor_map_settings` 39、`editor_footprint` 33、`editor_deployment_behavior` 10、`editor_region_workflow` 47。
  - `check_tide_keep_siege` 20、`check_tide_field_maps` 16、`editor_object_check` 8、`editor_town_workshop` 13、`editor_edge_slopes` 4。

## しなかったこと
- 崖（段差で登れない境目）は、マスそのものには立てるので数えていない。区域から出られない時は、これまでどおり「攻め側から守り側へ歩いて行けません」の注意で知らせる。
