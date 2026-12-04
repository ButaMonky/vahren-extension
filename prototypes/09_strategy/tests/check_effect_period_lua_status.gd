# 周期Luaで付けた状態が実戦の攻撃と途中保存で働くことを確かめる。
extends SceneTree

const Active := preload("res://scripts/strategy/active_battle_save.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const Editor := preload("res://scripts/strategy/scenario_effect_editor.gd")
const RULE := "test_scripted_morale"
const BUFF := "test_morale_surge"
const CONTINUOUS := "test_only_on_ground"
const SOURCE := 'if battle_tick() == 30 then\n\tdamage(4)\n\tapply_status("test_morale_surge")\nend'
var _passed := 0
var _failed := 0


# 自動読み込みの準備を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 通常の戦闘と、作者の下見で同じ条件を使う。
func _run() -> void:
	var sim := _fixture(SOURCE)
	var immune := _fixture(SOURCE, 1.0)
	var half := _fixture(SOURCE, 0.5)
	_check(sim.prepare_checkpoint(), "周期の手前で途中保存を準備")
	var base_damage := 0.0
	for i in 29:
		sim.step()
		immune.step()
		half.step()
		var hit := _attack_damage(sim)
		if hit > 0.0:
			base_damage = hit
	_check(base_damage == 10.0 and not _has_status(sim) and sim.hp[0] == sim.max_hp[0],
		"条件を満たさない周期までは味方の攻撃と体力が変わらない")
	sim.step()
	immune.step()
	half.step()
	_check(_has_status(sim) and sim.hp[0] == sim.max_hp[0] - 4, "同じ周期のダメージと強化を一緒に適用する")
	_check(not _has_status(immune) and immune.hp[0] == immune.max_hp[0] - 4 and _has_status(half),
		"強化だけに対象の耐性を使う")
	var bytes := sim.capture_checkpoint()
	var resumed := _fixture(SOURCE)
	_check(not bytes.is_empty() and resumed.prepare_checkpoint() and resumed.restore_checkpoint(bytes)
		and _has_status(resumed), "周期直後の保存から体力と強化を保持して再開する")
	var stronger := false
	var half_strength := false
	var return_to_normal := false
	for i in range(31, 62):
		sim.step()
		resumed.step()
		half.step()
		var full_damage := _attack_damage(sim)
		var half_damage := _attack_damage(half)
		stronger = stronger or full_damage == 20.0
		half_strength = half_strength or half_damage == 15.0
		if i >= 46:
			return_to_normal = return_to_normal or full_damage == 10.0
	_check(stronger and half_strength, "実際の攻撃力が倍になり、耐性50%で補正が半分になる")
	_check(return_to_normal and not _has_status(sim) and sim.hp[0] == sim.max_hp[0] - 4,
		"持続時間で終わり、次の周期で条件が偽なら再付与しない")
	_check(resumed.capture_checkpoint() == sim.capture_checkpoint(), "途中保存からの次の攻撃・失効・周期が直進と一致する")
	var only_status := _fixture('apply_status("test_morale_surge")')
	for i in 30:
		only_status.step()
	_check(_has_status(only_status) and only_status.hp[0] == only_status.max_hp[0],
		"体力の指定なしで状態だけ付けられる")
	var stacking := _fixture('apply_status("test_morale_surge")')
	for i in 12:
		stacking.step()
	_check(_status_stacks(stacking) == 3, "繰り返した周期でも状態の重なり上限を守る")
	var healing := _fixture('if battle_tick() == 3 then damage(6) else heal(3)\napply_status("test_morale_surge") end')
	for i in 6:
		healing.step()
	_check(_has_status(healing) and healing.hp[0] == healing.max_hp[0] - 3, "回復と状態も一緒に使える")
	var dying := _fixture('damage(9999)\napply_status("test_morale_surge")')
	for i in 30:
		dying.step()
	_check(dying.alive[0] == 0 and not _has_status(dying), "同じ刻みに倒れた対象には状態を付けない")
	for sample: Array in [
		['damage(7)\napply_status("not_a_real_status")', "知らないID"],
		['damage(7)\napply_status("test_only_on_ground")', "時間のないID"],
		['damage(7)\napply_status("test_morale_surge\\0suffix")', "途中にヌルが含まれるID"],
		['damage(7)\napply_status("test_morale_surge")\napply_status("test_morale_surge")', "状態の二重指定"],
		['damage(7)\napply_status("test_morale_surge")\nundefined_call()', "後から起きたエラー"],
		['apply_status("test_morale_surge")\nheal(1)\ndamage(7)', "体力の二重指定"],
	]:
		var bad := _fixture(sample[0])
		for i in 30:
			bad.step()
		_check(bad.hp[0] == bad.max_hp[0] and not _has_status(bad),
			"%sでは状態と体力の両方を取り消す" % sample[1])
	await _author()
	print("周期Luaの条件付き状態　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 本物の命中について、実際に計算されたダメージを読む。
func _attack_damage(sim: Sim) -> float:
	var raw: PackedFloat32Array = sim.native.get_events()
	for i in range(0, raw.size(), 5):
		if int(raw[i]) == 0 and int(raw[i + 1]) == 0 and int(raw[i + 2]) == 1:
			return raw[i + 4]
	return 0.0


# ネイティブに登録された状態の一覧を読む。
func _has_status(sim: Sim) -> bool:
	return _status_stacks(sim) > 0


# 状態の重なりは戦闘の状態一覧を読む。
func _status_stacks(sim: Sim) -> int:
	var active: PackedInt32Array = sim.native.get_unit_effects(0)
	for i in range(0, active.size(), 3):
		if active[i] == sim.effect_ids.find(BUFF):
			return active[i + 1]
	return 0


# 製品の通常戦闘の入口から、動かない2人を戦わせる。
func _fixture(source: String, resistance := 0.0) -> Sim:
	var data := Loader.load_all()
	data.rules.damage_random = 0.0
	data.effects[RULE] = {"name": "胆力を試す地面", "duration_sec": 3.0,
		"period_sec": 0.1, "period_lua": source}
	data.effects[BUFF] = {"name": "高揚", "duration_sec": 0.5, "atk_mul": 2.0, "stack": "add", "max_stacks": 3, "resist": "morale"}
	data.effects[CONTINUOUS] = {"name": "地面に立つ間だけ", "duration_sec": 0.0}
	data.terrains.grass.effects = [{"id": RULE, "stacks": 1}]
	data.units.caster = data.units.soldier.merged({"hp": 100.0, "atk": 10.0, "speed": 0.0, "radius": 0.2,
		"range": 2.0, "cooldown": 0.01, "ranged": true, "resist": {"morale": resistance}}, true)
	data.units.target = data.units.soldier.merged({"hp": 9999.0, "def": 0.0, "speed": 0.0,
		"range": 0.0, "radius": 0.2}, true)
	var map := Map.blank_dict(8, 6)
	map.terrain_palette = {"g": "grass", "s": "sand"}
	for y in 6:
		map.terrain[y] = "ggssssss"
	data.map = map
	data.stage = {"squads": [
		{"leader": "caster", "team": 0, "x": 1.5, "y": 2.5, "facing": [1, 0], "troops": [], "hold": true},
		{"leader": "target", "team": 1, "x": 3.5, "y": 2.5, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	data.gimmicks = []
	var sim := Active.make_sim(data, 3120)
	for team in 2:
		sim.set_auto(team, false)
	return sim


# 同じ本文を作者の画面で試し、効果の名前とIDを確認する。
func _author() -> void:
	root.size = Vector2i(1920, 1080)
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	scenario.effect_defs = {RULE: {"name": "胆力を試す地面", "duration_sec": 3, "period_lua": ""},
		BUFF: {"name": "高揚", "duration_sec": 0.5, "atk_mul": 2.0}}
	var editor := Editor.new()
	editor.scenario = scenario
	root.add_child(editor)
	editor.popup_centered(Vector2i(780, 650))
	await process_frame
	var list := editor.find_child("ScenarioEffectList", true, false) as ItemList
	for index in list.item_count:
		if list.get_item_metadata(index) == RULE:
			list.select(index)
			list.item_selected.emit(index)
			break
	var button := editor.find_child("ScenarioEffectPeriodLua", true, false) as Button
	if not _check(button != null, "作品の周期Luaに入口がある"):
		editor.queue_free()
		await process_frame
		return
	button.pressed.emit()
	await process_frame
	var edit := editor.find_child("ScenarioEffectPeriodSource", true, false) as CodeEdit
	var result := editor.find_child("ScenarioEffectPeriodResult", true, false) as Label
	var trial := editor.find_child("ScenarioEffectPeriodTry", true, false) as Button
	var save := editor.find_child("ScenarioEffectPeriodSave", true, false) as Button
	var help := edit.get_window().find_child("LuaSourceReference", true, false) as Button
	await _use_button(help)
	await process_frame
	var reference := edit.get_node("LuaAuthorReference")
	var context := reference.find_child("LuaReferenceContext", true, false) as OptionButton
	_check(context.get_selected_metadata() == "period", "周期Luaの欄から周期効果の用例を開く")
	var insert := reference.find_child("LuaReferenceInsert", true, false) as Button
	await _use_button(insert)
	await process_frame
	await _use_button(trial)
	_check(edit.text.contains("heal(4)") and result.text.contains("+4.00")
		and scenario.effect_defs[RULE].period_lua.is_empty(), "挿入した回復の用例を保存前に試せる")
	edit.text = SOURCE
	await _use_button(trial)
	_check(result.text.contains("高揚") and result.text.contains(BUFF) and result.text.contains("-4.00"),
		"下見に体力の変化と状態の名前・IDを一緒に表示する")
	var capture := OS.get_environment("VAHREN_EFFECT_BUFF_SCREENSHOT")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		var popup := edit.get_window()
		_check(popup.position.x >= 0 and popup.position.y >= 0
			and popup.position.x + popup.size.x <= root.size.x and popup.position.y + popup.size.y <= root.size.y,
			"周期Luaの下見が1920×1080に収まる")
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "実画面の下見を撮影する")
	edit.text = 'damage(1)\napply_status("missing_from_preview")'
	await _use_button(trial)
	_check(result.text.contains("missing_from_preview") and not result.text.contains("-1.00"),
		"下見の知らないIDはエラーを表示し、体力変化を表示しない")
	edit.text = SOURCE
	await _use_button(save)
	_check(scenario.effect_defs[RULE].period_lua == SOURCE, "Lua本文をそのまま作品に保存する")
	editor.queue_free()
	await process_frame


# 実画面では埋め込み窓の座標をドライバーに渡し、画面なしでは信号から呼ぶ。
func _use_button(button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
	else:
		var window := button.get_window()
		var at := Vector2(window.position) + window.get_final_transform() * button.get_global_rect().get_center()
		var move := InputEventMouseMotion.new()
		move.position = at
		root.push_input(move, true)
		for down: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.position = at
			click.button_index = MOUSE_BUTTON_LEFT
			click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			click.pressed = down
			root.push_input(click, true)
	await process_frame


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
