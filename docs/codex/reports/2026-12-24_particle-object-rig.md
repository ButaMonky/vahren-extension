# パーティクル拡張② ボーンの人物を粒の発生源にする（2026-12-24）

仕様：docs/codex/tasks/PARTICLE-OBJECT-SOURCE.md（作者の要望で、前回の制限だったボーンの人物に対応）

## 何をしたか
- GPU粒子の帯の発生源「舞台の物（帯）」で、ボーンで動く人物（立ち絵の source が .json）も選べるようにした。保存形式は変えていない（`emitter.kind = "object"` のまま）。
- GPU帯の開始時の姿勢の人物を透明な描き先に1回描き、その絵から粒と「消えていく写し」を作る。人物の基準点（動きの文書の原点）が立ち絵の X・Y に重なる。
- 1コマ描き（書き出し）は、人物の絵が出来るまで待ってから写し取る。
- 一枚絵の結果は変わらない。技の側の粒は触っていない。

## 試験
- check_gpu_particle_object_source 69/0、editor_gpu_particle_object_source_view 39/0（画面つき）
- 既存：check_gpu_particle_presets 98/0、check_cutscene_gpu_authoring 26/0、check_cutscene_gpu_parent_motion 39/0、check_cutscene_gpu_text_authoring 21/0、check_cutscene_gpu_config 22/0、check_cutscene_gpu_curve_editor 14/0（ここまで画面つき）、cutscene_gpu_particles 45/0、editor_issue_1137 28/0、editor_particle_glow_seek 19/0、editor_issue_1645_particle_output 356/0、check_issue_2229_flash_erase_gpu 21/0
- editor_particle_glow_load 38/2 と editor_issue_1645_frame_buffer_composite の失敗は元からのもの。

## 制限
- 写しは帯の開始時の姿勢で止まる。歩きなどで動いている人物は、ワイプが始まる瞬間に姿勢がわずかに飛ぶことがある。
- 絵は拡大率1倍の大きさで作る。小さいドット絵の人物を大きく拡大すると、回転した部品の写しが立ち絵よりギザつく。
- 部品の外接矩形は縦横 4096 画素まで。大きい人物は「画像を調べる間隔」を広げないと粒の数が多くなる。
- 再生中に途中の時刻へ直接飛ぶと、人物の絵が出来るまで1コマだけ粒が出ない。
- 立ち絵に掛けた効果（フィルター・枠）は写しに含まない（一枚絵と同じ）。
- 部隊・動画などは、まだ発生源にできない。
