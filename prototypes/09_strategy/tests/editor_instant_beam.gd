# 光線を画面で作って開き直し、人材に割り当てて通常戦闘まで進める。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const SkillEditor := preload("res://scripts/strategy/combat_skill_editor.gd")
const TITLE := "水路を照らす光"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var path := "user://instant-beam-%d.json" % Time.get_ticks_usec()
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	var dialog := _open_skills(editor)
	if not _check(dialog != null and _press(dialog, "光線を追加"), "技エディターで光線を追加する"):
		_finish()
		return
	var id: String = dialog._active
	var title := dialog.find_child("SkillName", true, false) as LineEdit
	title.text = TITLE
	title.text_changed.emit(TITLE)
	var values := {"SkillReach": 8.25, "SkillBeamWidth": 1.25, "SkillBeamForward": 0.25, "SkillBeamSide": 0.50}
	for key: String in values:
		var field := dialog.find_child(key, true, false) as SpinBox
		field.value = values[key]
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false)
	_check(not preview.active and preview.beam_hit_ids().is_empty(), "発動前は誰にも当たらない")
	seek.value = seek.step
	_check(preview.active and preview.beam_origin() == Vector2(0.25, 0.50)
		and preview.beam_hit_ids() == PackedInt32Array([0, 1]), "発動コマで幅に含まれる標的をまとめて光らせる")
	var width := dialog.find_child("SkillBeamWidth", true, false) as SpinBox
	width.value = 0.1
	_check(preview.beam_hit_ids() == PackedInt32Array([1]), "幅を狭めると同じコマでも命中先が変わる")
	width.value = values.SkillBeamWidth
	var reach := dialog.find_child("SkillReach", true, false) as SpinBox
	reach.value = 2.5
	_check(preview.beam_hit_ids() == PackedInt32Array([0]), "射程を縮めると奥の標的には当たらない")
	reach.value = values.SkillReach
	var side := dialog.find_child("SkillBeamSide", true, false) as SpinBox
	side.value = -1.25
	_check(preview.beam_hit_ids() == PackedInt32Array([2]), "発射点を左へずらすと別の標的に当たる")
	side.value = values.SkillBeamSide
	seek.value = seek.max_value
	_check(not preview.active and preview.beam_hit_ids().is_empty(), "次のコマにはもう当たらない")
	seek.value = seek.step
	_check(preview.active and preview.beam_hit_ids() == PackedInt32Array([0, 1]), "戻したコマも同じ結果を示す")
	var expected: Dictionary = editor.doc.data.battle_skills[id].duplicate(true)
	await _capture(dialog, "VAHREN_BEAM_EDITOR_CAPTURE")
	editor._save(path)
	editor.queue_free()
	await process_frame

	editor = Editor.new()
	root.add_child(editor)
	editor._load(path)
	if not _check(editor.doc.data.get("battle_skills", {}).get(id) == expected and expected.name == TITLE,
			"保存した名前・射程・幅・発射点を別の編集画面で開き直す"):
		_finish()
		return
	dialog = _open_skills(editor)
	for i in dialog._skills.item_count:
		if dialog._skills.get_item_metadata(i) == id:
			dialog._skills.select(i)
			dialog._skills.item_selected.emit(i)
	_check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].battle_skill == id,
		"開き直した技を選んだ人材に割り当てる")
	editor._save(path)
	var reopened := Editor.Document.new()
	if not _check(reopened.open(path) == OK and reopened.data.persons[0].battle_skill == id, "人材に設定した技も保存する"):
		_finish()
		return
	DirAccess.remove_absolute(path)
	var core = Strategy.make_core(reopened.data)
	for faction: Dictionary in core.scenario.factions:
		faction.player = faction.id == "blue"
	core.new_game(41902)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var departure := Battle.build_stage(core, attack, "attack")
	_check(departure.squads[0].get("leader_skill") == expected and not departure.squads[1].has("leader_skill"),
		"戦略から出撃するとき、本人だけに保存した光線が渡る")
	editor.queue_free()
	await process_frame
	await _battle(departure.squads[0])
	_compare_piercing()
	_finish()


# 通常戦闘シーンで、表示・体力・命中を発動コマに照らし合わせる。
func _battle(participant: Dictionary) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 41902
	var skill: Dictionary = participant.leader_skill
	stage.squads[0].leader = participant.leader
	stage.squads[0].leader_skill = skill
	for squad: Dictionary in stage.squads:
		squad.hold = true
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常戦闘を開く"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	sim.want_events = true
	var caster: int = sim.squad_leader[0]
	var target: int = sim.squad_leader[1]
	var layer: Node2D = game.view._beam_layer
	if _check(layer != null, "保存した光線の戦闘表示を使う"):
		var prior_hp: float = sim.hp[target]
		var beam := PackedFloat32Array()
		var prior_clear := true
		var expected_start := Vector2.ZERO
		var muzzle: Dictionary = skill.projectile_muzzle
		for i in 150:
			var foot: Vector2 = sim.pos[caster]
			var heading := foot.direction_to(sim.pos[target])
			var side := Vector2(-heading.y, heading.x)
			expected_start = foot + heading * float(muzzle.forward) + side * float(muzzle.side)
			_step(game)
			beam = sim.native.get_instant_beams()
			if not beam.is_empty():
				break
			prior_clear = prior_clear and sim.hp[target] == prior_hp
		if _check(beam.size() == 6 and layer.flashes.size() == 1, "光線を発動したコマに戦闘画面へ渡す"):
			var start := Vector2(beam[1], beam[2])
			var end := Vector2(beam[3], beam[4])
			_check(int(beam[0]) == caster and layer.flashes[0].start == start and layer.flashes[0].end == end
				and start.is_equal_approx(expected_start)
				and is_equal_approx(start.distance_to(end), float(skill.reach))
				and is_equal_approx(beam[5], float(skill.width)), "保存した設定で戦闘の線分を表示する")
			var hit: bool = sim.events.any(func(event: Dictionary) -> bool:
				return event.type == "hit" and event.from == caster and event.to == target)
			_check(prior_clear and hit and sim.hp[target] < prior_hp, "初めて光ったコマで相手の体力が減る")
			print("光線の戦闘記録　刻み %d、相手の体力 %.2f → %.2f" % [sim.tick, prior_hp, sim.hp[target]])
			await _capture(root, "VAHREN_BEAM_BATTLE_CAPTURE")
			_step(game)
			_check(sim.native.get_instant_beams().is_empty() and not sim.events.any(func(event: Dictionary) -> bool:
				return event.type == "hit" and event.from == caster), "残光の間に追加の命中はない")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


# 戦闘の刻みと画面へ伝える処理を一組で進める。
func _step(game: Node) -> void:
	game.sim.step()
	game.view.on_step()


# 貫通弾は標的の中心まで進むと下見で光る。体の端で当たる戦闘と同じ配置で比べる。
func _compare_piercing() -> void:
	var preview := SkillEditor.SkillPreview.new()
	preview.skill = Skill.piercing_shot("比較用の貫通弾")
	preview.skill.merge({"reach": 4.0, "distance": 6.0, "speed": 12.0}, true)
	var ground := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	ground.resize(16 * 12)
	walk.resize(ground.size())
	walk.fill(1)
	cost.resize(ground.size())
	cost.fill(10)
	var battle: Object = ClassDB.instantiate("BattleNative")
	battle.set_map(16, 12, ground, walk, cost, ground)
	battle.set_rules({"tick_rate": 30, "damage_random": 0})
	var caster: int = battle.add_unit_type(Skill.apply({"hp": 100, "atk": 20, "speed": 0,
		"radius": 0.25, "cooldown": 10}, preview.skill))
	var target: int = battle.add_unit_type({"hp": 100, "speed": 0, "radius": 0.25, "range": 0, "ranged": true})
	battle.begin(41902)
	var start := Vector2(2.5, 5.5)
	battle.add_squad(0, caster, start, Vector2.RIGHT)
	for mark: float in preview.piercing_marks():
		battle.add_squad(1, target, start + Vector2(mark, 0), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	var launched := false
	for i in 320:
		battle.step()
		if not battle.get_piercing_shots().is_empty():
			launched = true
			break
	var estimated: Array[int] = []
	var observed: Array[int] = []
	for after_launch in range(1, 17):
		preview.time = after_launch / SkillEditor.PREVIEW_TICK_RATE
		while estimated.size() < preview.piercing_hit_count:
			estimated.append(after_launch)
		battle.step()
		var events: PackedFloat32Array = battle.get_events()
		for i in range(0, events.size(), 5):
			if events[i] == 0 and events[i + 1] == 0:
				observed.append(after_launch)
	preview.free()
	_check(launched and estimated.size() == 3 and observed.size() == 3, "貫通弾で三体の命中コマを下見と戦闘から取る")
	print("貫通弾の命中コマ（発射から）　下見 %s、戦闘 %s" % [estimated, observed])


# 戦略エディターの通常の入口から技エディターを開く。
func _open_skills(editor: Control) -> Window:
	if not _press(editor, "技を作る…"):
		return null
	return editor.get_child(editor.get_child_count() - 1) as Window


# 対象のボタンを利用者と同じ経路で動かす。
func _press(parent: Node, label: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return false


# 指定したときだけ確認画面を保存する。
func _capture(window: Window, key: String) -> void:
	var path := OS.get_environment(key)
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(window.get_texture().get_image().save_png(path) == OK, "確認画面を保存する")


# 結果を数え、失敗の詳細だけを出す。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


# まとめて結果を返す。
func _finish() -> void:
	print("光線の制作と通常戦闘　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
