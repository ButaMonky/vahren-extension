# 成長③（#1361）：戦果の画面の転職の行を、実際のマウス入力で押して確かめる。
#   プレイヤーの隊長は「○○は転職できます」と「各転職先／しない」のボタン、兵と CPU の隊長は結果の行だけ。
extends SceneTree

const ClassChange := preload("res://tests/check_growth_class_change.gd")
const SCENE := "res://scenes/strategy.tscn"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var bridge := root.get_node("Bridge")
	var core = ClassChange.make_core()
	# 1回目：転職先を選ぶ。
	var game := await _open_result(bridge, core)
	var box := game.find_child("ClassChange_p01", true, false) as Container
	if _check(box != null and _has_text(box, "%sは転職できます：剣士→騎士／槍騎士" % core.persons.p01.name), "プレイヤーの隊長に転職できることを出す"):
		_check(_has_text(game.dialog, "槍兵1人が騎兵になった"), "兵の自動転職を戦果に出す")
		_check(_has_text(game.dialog, "から騎士に転職した"), "CPU の隊長の自動転職を戦果に出す")
		var lancer := box.find_child("ClassChangeTo_t_lancer", true, false) as Button
		_check(lancer != null and box.find_child("ClassChangeTo_t_knight", true, false) != null
			and box.find_child("ClassChangeSkip", true, false) != null, "転職先ごとのボタンと「しない」がある")
		if lancer != null:
			await _click(lancer)
			_check(core.persons.p01.leader == "t_lancer" and _has_text(box, "%sが剣士から槍騎士に転職した" % core.persons.p01.name),
				"マウスで押した転職先へ転職する")
	_close(game)
	await process_frame
	# 2回目：しないを選ぶと変わらず、次の戦果でまた聞く。
	core = ClassChange.make_core()
	game = await _open_result(bridge, core)
	box = game.find_child("ClassChange_p01", true, false) as Container
	var skip := box.find_child("ClassChangeSkip", true, false) as Button if box != null else null
	if _check(skip != null, "2回目の戦果にも転職の行がある"):
		await _click(skip)
		_check(core.persons.p01.leader == "t_sword" and _has_text(box, "転職しなかった"), "「しない」では兵種を変えない")
	_close(game)
	await process_frame
	game = await _open_result(bridge, core, false)
	_check(game.find_child("ClassChange_p01", true, false) != null, "しないを選んでも次の戦果でまた聞く")
	# 選ばずに閉じると「しない」扱い。
	game._close_dialog()
	await process_frame
	_check(core.persons.p01.leader == "t_sword", "選ばずに閉じたら兵種はそのまま")
	_close(game)
	bridge.core = null
	print("戦果の画面の転職　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 人材を転職できる状態にして、戦闘から戻った戦果の画面を開く。
func _open_result(bridge: Node, core, prepare := true) -> Node:
	var p: Dictionary = core.persons.p01
	if prepare:
		p.leader = "t_sword"
		p.level = 3
		p.exp = 0
		p.troop = "t_spear"
		core.set_troop_count(p, 2, true)
		p.troop_ranks = [[3, 0], [1, 0]]
	var target := ""
	for bid: String in core.base_order:
		if String(core.bases[bid].owner) != String(p.faction) and not core.persons_in(bid, core.bases[bid].owner).is_empty():
			target = bid
			break
	var attack: Dictionary = core.make_attack(["p01"], target)
	for id: String in attack.defenders:
		core.persons[id].leader = "t_sword"
		core.persons[id].level = 3
	bridge.core = core
	bridge.battle_request = {"attack": attack}
	bridge.battle_result = {"winner": "attack", "survivors": {"p01": {"leader": true, "troops": int(p.troops)}}}
	bridge.battle_save_id = ""
	var game: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(game)
	for i in 4:
		await process_frame
	return game


func _close(game: Node) -> void:
	root.remove_child(game)
	game.queue_free()


func _has_text(node: Node, text: String) -> bool:
	if node == null:
		return false
	for label: Node in node.find_children("*", "Label", true, false):
		if text in (label as Label).text and (label as Label).is_visible_in_tree():
			return true
	return false


# 実際のマウスの押し・離しを画面へ流す。
func _click(control: Control) -> void:
	var position := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		root.push_input(event, true)
	for i in 3:
		await process_frame


func _check(ok: bool, title: String) -> bool:
	print(("ok " if ok else "NG ") + title)
	if ok:
		_passed += 1
	else:
		_failed += 1
	return ok
