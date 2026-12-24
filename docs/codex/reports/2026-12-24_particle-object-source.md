# パーティクル拡張②④ 舞台の物から粒を出す・物に付いていく（2026-12-24）

仕様：docs/codex/tasks/PARTICLE-OBJECT-SOURCE.md（作者承認、図 particle-expansion-plan.png の②④）

## 何をしたか
- GPU粒子の帯の発生源に「舞台の物（帯）」（`emitter.kind = "object"`, `emitter.target`）を足した。立ち絵の絵の形から粒が出る。ワイプがあると、ワイプの開始後は立ち絵を描かず、帯の中の「消えていく写し」が代わりに描く（人物が粒になってほどける）。
- 「付いていく先」（`attach: {target, x, y}`）を足した。付ける先の帯自身のキーの動きを 1/30 秒ごとに調べて position_keys に直すので、出た粒は置いていかれる（尾を引く）。
- 右パネルに「発生源にする帯」「付いていく先」「ずれ X・Y」の欄。使われている帯は外せない。
- 見本「消える：人物が粒になる（ワイプ）」を足した。
- 保存は項目を足すだけ。古い台本の検査・見た目は変わらない。技の側の粒は触っていない。

## 今回の制限
- 発生源にできるのは一枚絵（PNG）の立ち絵。ボーンの人物（.json）は次の PR で対応する（作者の要望）。
- 付いていく動きは、付ける先の帯自身のキーだけを見る（グループ・スクリプト・親の動きは見ない）。

## 試験
- 新規 check_gpu_particle_object_source 40/0、editor_gpu_particle_object_source_view 27/0（画面つき）
- 既存：check_gpu_particle_presets 98/0、check_cutscene_gpu_text_authoring 21/0、editor_issue_1137 28/0、check_cutscene_gpu_authoring 26/0、check_cutscene_gpu_config 22/0、check_cutscene_gpu_curve_editor 14/0、check_cutscene_gpu_parent_motion 39/0、check_issue_2229_flash_erase_gpu 21/0、cutscene_gpu_particles 45/0（blur 14/0・meander 20/0・transfer 12/0）、editor_issue_1645_particle_output 356/0、editor_particle_glow_seek 19/0
- editor_particle_glow_load 38/2 は基準ブランチでも同じ2件が失敗（元からの失敗）。
