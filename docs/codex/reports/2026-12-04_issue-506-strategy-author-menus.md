# #506 戦略地図で保存と制作画面を見つける

| 作者の操作 | 位置 |
| --- | --- |
| 開く、上書き、別名、作品の持ち出し、作品の設定 | ファイル |
| 地図の編集を戻す、やり直す | 編集。履歴が空の項目は無効。 |
| 勢力、人材、人材の動き、兵種と配属、装備、技、効果 | データ |
| 戦闘や戦略の出来事 | イベント |
| 背景画像、作品の検査 | ツール |
| すぐ保存する、作品を遊んで確かめる | メニューの横の「保存」「試遊」。Ctrl+Sも従来通り。 |

1366×768の試作では、操作を一列から探す必要がありました。RPGツクールのメニューとGodotのプロジェクト設定を参考に、「作品を扱う」「作品の中を編集する」「試す」の場所を分かりやすくしました。[RPGツクールMVのメニュー](https://rpgmakerofficial.com/product/MV_Help/page/01_04.html) [Godotのプロジェクト設定](https://docs.godotengine.org/en/stable/tutorials/editor/project_settings.html)

![変更前の戦略地図の上段](images/2026-12-04_strategy-menu-before.png)
![変更後の戦略地図の上段とデータメニュー](images/2026-12-04_strategy-menu-after.png)

## 確認

1920×1080と1366×768のWindows実画面で、メニューをクリックして技の画面を開き、ファイルの保存をクリックし、Ctrl+Sで同じファイルを上書きしました。初期状態で編集の履歴が無効なことも確認しました。専用の実画面は23件成功、失敗0。変更前はメニューの入口がなく、画面なしの試験は成功0、失敗2でした。

既存の作者経路試験は、操作の内容と合否条件を保ちながら、移動したコマンドだけメニューの項目から起動するようにしました。保存・読み書き・出撃の仕組みとC++は変更していません。

1. 戦略地図を開き、「データ」に人材・兵種・技・効果などが並ぶことを確認する。
2. 「データ」→「技を作る…」で実際に技の画面を開く。
3. 作品名を変え、保存ボタンを押す。もう一度変えてCtrl+Sを押し、同じファイルに反映されたことを確認する。
4. 上段の「試遊」を押し、今の作品の試遊が始まることを確認する。

開始コミット `5c136bd`、作業ブランチ `codex/strategy-author-menus`。#506 のうち、#513 が先に取り込んだ上書き保存を維持し、上段の操作を整理しました。

### 関連試験

既存の試験は重複を除いて40本、成功909件を確認しました。専用の画面なし試験は20件成功。演出側の #583 を取り込んだ状態で、演出の操作帯19件も通りました。

空の作品から通常戦闘と結末62件、潮道の見張り隊の実画面66件、欠けた素材の修復44件、Ctrl+Sと保存ボタン6件を含みます。素材の修復試験は既に #576 で移動していた作品名の画面を開くようにしました。描画比較や複数プロセスを条件とする一部の試験はこの実行に含めていません。

並列確認中、着弾後の技の試験で出撃に進めないことが一度、個別の初回終了時に解放の警告が一度出ました。起点と最終の個別実行は両方成功30、失敗0で、警告は再現しませんでした。東の港の試験は画面なしでは終了しなかったため、実画面で勝利と敗北を確認しました。

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-506-strategy-author-menus.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_strategy-menu-after.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_strategy-menu-before.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd）
OK  prototypes/09_strategy/tests/check_area_pulse_editor.gd（許可：prototypes/09_strategy/tests/check_area_pulse_editor.gd）
OK  prototypes/09_strategy/tests/check_area_skill_editor.gd（許可：prototypes/09_strategy/tests/check_area_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_battle_cutscene.gd（許可：prototypes/09_strategy/tests/check_battle_cutscene.gd）
OK  prototypes/09_strategy/tests/check_combat_skill_editor.gd（許可：prototypes/09_strategy/tests/check_combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_heal_skill_editor.gd（許可：prototypes/09_strategy/tests/check_heal_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_homing_skill_editor.gd（許可：prototypes/09_strategy/tests/check_homing_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_piercing_skill_editor.gd（許可：prototypes/09_strategy/tests/check_piercing_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_portable_campaign_endings.gd（許可：prototypes/09_strategy/tests/check_portable_campaign_endings.gd）
OK  prototypes/09_strategy/tests/check_portable_scenario.gd（許可：prototypes/09_strategy/tests/check_portable_scenario.gd）
OK  prototypes/09_strategy/tests/check_scenario_unit_motion.gd（許可：prototypes/09_strategy/tests/check_scenario_unit_motion.gd）
OK  prototypes/09_strategy/tests/check_strategy_new_project.gd（許可：prototypes/09_strategy/tests/check_strategy_new_project.gd）
OK  prototypes/09_strategy/tests/check_strategy_person_editor.gd（許可：prototypes/09_strategy/tests/check_strategy_person_editor.gd）
OK  prototypes/09_strategy/tests/check_strategy_project_inspector.gd（許可：prototypes/09_strategy/tests/check_strategy_project_inspector.gd）
OK  prototypes/09_strategy/tests/check_summon_skill_editor.gd（許可：prototypes/09_strategy/tests/check_summon_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_unit_roster_editor.gd（許可：prototypes/09_strategy/tests/check_unit_roster_editor.gd）
OK  prototypes/09_strategy/tests/editor_area_burst_particle_presets.gd（許可：prototypes/09_strategy/tests/editor_area_burst_particle_presets.gd）
OK  prototypes/09_strategy/tests/editor_beam_particle_presets.gd（許可：prototypes/09_strategy/tests/editor_beam_particle_presets.gd）
OK  prototypes/09_strategy/tests/editor_blank_project_campaign.gd（許可：prototypes/09_strategy/tests/editor_blank_project_campaign.gd）
OK  prototypes/09_strategy/tests/editor_chain_skill.gd（許可：prototypes/09_strategy/tests/editor_chain_skill.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_camera_shake.gd（許可：prototypes/09_strategy/tests/editor_cutscene_camera_shake.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_emission_shapes.gd（許可：prototypes/09_strategy/tests/editor_cutscene_emission_shapes.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_particle_sprites.gd（許可：prototypes/09_strategy/tests/editor_cutscene_particle_sprites.gd）
OK  prototypes/09_strategy/tests/editor_fixed_strike_particles.gd（許可：prototypes/09_strategy/tests/editor_fixed_strike_particles.gd）
OK  prototypes/09_strategy/tests/editor_ground_skill.gd（許可：prototypes/09_strategy/tests/editor_ground_skill.gd）
OK  prototypes/09_strategy/tests/editor_ground_skill_particles.gd（許可：prototypes/09_strategy/tests/editor_ground_skill_particles.gd）
OK  prototypes/09_strategy/tests/editor_homing_impact_splash.gd（許可：prototypes/09_strategy/tests/editor_homing_impact_splash.gd）
OK  prototypes/09_strategy/tests/editor_instant_beam.gd（許可：prototypes/09_strategy/tests/editor_instant_beam.gd）
OK  prototypes/09_strategy/tests/editor_lunge_strike.gd（許可：prototypes/09_strategy/tests/editor_lunge_strike.gd）
OK  prototypes/09_strategy/tests/editor_on_hit_skill.gd（許可：prototypes/09_strategy/tests/editor_on_hit_skill.gd）
OK  prototypes/09_strategy/tests/editor_projectile_muzzle.gd（許可：prototypes/09_strategy/tests/editor_projectile_muzzle.gd）
OK  prototypes/09_strategy/tests/editor_projectile_particle_presets.gd（許可：prototypes/09_strategy/tests/editor_projectile_particle_presets.gd）
OK  prototypes/09_strategy/tests/editor_projectile_volley.gd（許可：prototypes/09_strategy/tests/editor_projectile_volley.gd）
OK  prototypes/09_strategy/tests/editor_ricochet_skill.gd（許可：prototypes/09_strategy/tests/editor_ricochet_skill.gd）
OK  prototypes/09_strategy/tests/editor_scenario_asset_repair.gd（許可：prototypes/09_strategy/tests/editor_scenario_asset_repair.gd）
OK  prototypes/09_strategy/tests/editor_scenario_effects.gd（許可：prototypes/09_strategy/tests/editor_scenario_effects.gd）
OK  prototypes/09_strategy/tests/editor_scenario_equipment.gd（許可：prototypes/09_strategy/tests/editor_scenario_equipment.gd）
OK  prototypes/09_strategy/tests/editor_scenario_person_search.gd（許可：prototypes/09_strategy/tests/editor_scenario_person_search.gd）
OK  prototypes/09_strategy/tests/editor_skill_workspace.gd（許可：prototypes/09_strategy/tests/editor_skill_workspace.gd）
OK  prototypes/09_strategy/tests/editor_story_route_inspector.gd（許可：prototypes/09_strategy/tests/editor_story_route_inspector.gd）
OK  prototypes/09_strategy/tests/editor_strategy_author_menus.gd（許可：prototypes/09_strategy/tests/editor_strategy_author_menus.gd）
OK  prototypes/09_strategy/tests/editor_strategy_person_duplicate.gd（許可：prototypes/09_strategy/tests/editor_strategy_person_duplicate.gd）
OK  prototypes/09_strategy/tests/editor_summon_skill_particles.gd（許可：prototypes/09_strategy/tests/editor_summon_skill_particles.gd）
OK  prototypes/09_strategy/tests/strategy_menu_test_input.gd（許可：prototypes/09_strategy/tests/strategy_menu_test_input.gd）
結果：OK 47 件、NG 0 件
~~~
