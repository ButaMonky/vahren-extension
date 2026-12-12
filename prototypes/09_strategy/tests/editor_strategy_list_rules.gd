# #1594 段階Q3：人材登用の一覧の決まり（list_rules の recruit）を、本物のマウス・キーの入力で確かめる（描画あり）。
#   拠点を実クリック →「人材登用」を実クリック → 一覧のボタンの順が規則の順（外した人は出ない）。
#   Esc キーで閉じる。候補が0人の規則では「人材登用」ボタンが押せない。規則の無い作品は今の順。
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const CpuQuick := preload("res://scripts/strategy/cpu_quick.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const SCENE := "res://scenes/strategy.tscn"
const RECRUIT_RULE := "local ids = filter(list_candidates(), function(id) return id ~= \"p27\" end)\nreturn sort_by(ids, function(id) return -person_get(id, \"level\") end)"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var bridge := root.get_node("Bridge")
	# 規則あり：レベルの高い順で p27（クミク）が外れる
	var game := await _open(bridge, RECRUIT_RULE)
	await _click_base(game, "b01")
	_check(game.selected_base == "b01", "拠点 b01 を実クリックで選べた")
	var recruit := game.buttons["recruit"] as Button
	_check(not recruit.disabled, "候補がいるので「人材登用」が押せる")
	await _click(recruit)
	_check(game.dialog != null, "「人材登用」を実クリックで一覧が開く")
	var names := _dialog_buttons(game)
	var core = game.core
	var expected: Array = ["p26", "p28", "p25", "p29"].map(func(id: String) -> String: return core.persons[id]["name"])
	_check(names.size() >= expected.size() and names.slice(0, expected.size()) == expected,
		"一覧のボタンの順が規則の順（外した人は出ない）：%s" % str(names))
	_check(not names.has(core.persons["p27"]["name"]), "外した人（クミク）が一覧に出ない")
	_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	_check(game.dialog == null, "Esc キーで一覧が閉じる")
	_close(game, bridge)
	# 候補0人：ボタンが押せない
	game = await _open(bridge, "return {}")
	await _click_base(game, "b01")
	_check(game.buttons["recruit"].disabled, "候補が0人なら「人材登用」が押せない")
	_close(game, bridge)
	# 規則なし：今の順
	game = await _open(bridge, null)
	await _click_base(game, "b01")
	await _click(game.buttons["recruit"] as Button)
	names = _dialog_buttons(game)
	core = game.core
	var plain: Array = ["p25", "p26", "p27", "p28", "p29"].map(func(id: String) -> String: return core.persons[id]["name"])
	_check(names.size() >= 5 and names.slice(0, 5) == plain, "規則の無い作品は今までの順：%s" % str(names))
	_close(game, bridge)
	print("一覧の決まり（実クリック）　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# p25〜p29 を青の拠点 b01 に集めた作品で戦略画面を開く（青の番まで CPU を進める）。
func _open(bridge: Node, rule: Variant) -> Node:
	var d: Dictionary = DataLoader.load_json("res://data/strategy/scenario.json").duplicate(true)
	var levels := {"p25": 3, "p26": 9, "p27": 5, "p28": 7, "p29": 1}
	for p: Dictionary in d["persons"]:
		if levels.has(p["id"]):
			p["base"] = "b01"
			p["level"] = levels[p["id"]]
	if rule != null:
		d["list_rules"] = {"recruit": rule}
	var core = StrategyData.make_core(d)
	core.new_game(777)
	while core.current_faction() != core.player_faction():
		CpuQuick.run_turn(core)
	bridge.core = core
	bridge.battle_request = {}
	bridge.battle_result = {}
	bridge.battle_save_id = ""
	var game: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(game)
	for i in 4:
		await process_frame
	return game


func _close(game: Node, bridge: Node) -> void:
	game.queue_free()
	bridge.core = null


func _click_base(game: Node, bid: String) -> void:
	await _click_at(game.overlay as Control, game.base_pos(bid))


func _click(control: Control) -> void:
	await _click_at(control, control.size * 0.5)


# 実際のマウスの押し・離しを画面へ流す（root.push_input）。
func _click_at(control: Control, local: Vector2) -> void:
	var position := control.get_global_transform_with_canvas() * local
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		root.push_input(event, true)
	for i in 3:
		await process_frame


func _key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		root.push_input(event)


# 開いている一覧の人材ボタンの名前（先頭の名前だけ。「  Lv」の前まで）を上から順に。
func _dialog_buttons(game: Node) -> Array:
	var out: Array = []
	if game.dialog == null:
		return out
	for b: Node in game.dialog.find_children("*", "Button", true, false):
		var text := (b as Button).text
		if "  Lv" in text:
			out.append(text.split("  Lv")[0])
	return out


func _check(ok: bool, title: String) -> bool:
	print(("ok " if ok else "NG ") + title)
	if ok:
		_passed += 1
	else:
		_failed += 1
	return ok
