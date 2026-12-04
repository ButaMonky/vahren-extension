# 試験戦闘と戦略画面で、候補と選んだ部隊の絵・名前・人数を確かめる。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Setup := preload("res://scripts/editor/test_battle_setup.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")

var _passed := 0
var _failed := 0


class TrialFixture extends Setup:
	# 手元で最後に使った編成と独立した状態で始める。
	func _restore() -> void:
		pass


# オートロードがそろってから、実際の画面部品を開く。
func _initialize() -> void:
	call_deferred("_run")


# 試験は画面なしで実行でき、画面ありなら画像も残せる。
func _run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		var dims := OS.get_cmdline_user_args()[0].split("x")
		if dims.size() == 2:
			root.size = Vector2i(int(dims[0]), int(dims[1]))
	await _trial()
	await _strategy()
	print("編成のユニットチップ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 候補の絵、選び直した絵、追加部隊と兵0人を確かめる。
func _trial() -> void:
	var loaded := Loader.load_all()
	var battle_map := Map.new()
	battle_map.setup(loaded.map, loaded.terrains, loaded.rules, loaded.objects)
	var setup := TrialFixture.new()
	setup.map = battle_map
	setup.units = Loader.units_for({})
	setup.units["no_art"] = {"name": "画像のない兵種", "chip": {"image": "res://missing_%d.png"}}
	root.add_child(setup)
	setup.popup_centered()
	await process_frame
	var leader := setup.find_child("TrialAttackLeader", true, false) as OptionButton
	var troop := setup.find_child("TrialDefendTroop", true, false) as OptionButton
	setup._pick(leader, "knight")
	var knight := leader.get_item_icon(leader.selected)
	_check(knight != null and leader.icon == knight, "隊長の候補と選択中に同じチップ")
	setup._pick(troop, "soldier")
	var infantry := troop.get_item_icon(troop.selected)
	setup._pick(leader, "soldier")
	_check(infantry != null and leader.icon != null and infantry != leader.icon, "同じ歩兵でも攻めと守りの絵を使い分ける")
	setup._pick(leader, "knight")
	setup._pick(troop, "archer")
	troop.item_selected.emit(troop.selected)
	_check(infantry != null and troop.icon != null and troop.icon != infantry, "兵種の選び直しでチップが切り替わる")
	var extra_index: int = setup._extras.size()
	if extra_index < Loader.TEST_BATTLE_MAX_EXTRA:
		setup.add_squad(0, "griffin", "no_art", 0)
		var extra: Dictionary = setup._extras.back()
		_check(extra.leader.icon != null and extra.troop.icon == null and extra.troop.text == "画像のない兵種", "追加部隊は絵と文字で選べ、絵がなければ名前が残る")
		_check(setup._setup().extra_squads[extra_index].count == 0, "兵0人の設定をそのまま渡す")
	else:
		_check(false, "追加部隊に空きがある")
	await process_frame
	await process_frame
	_check(setup._extra_box.is_visible_in_tree(), "追加部隊の行が画面に出る")
	if DisplayServer.get_name() != "headless":
		_check(Rect2(Vector2.ZERO, Vector2(setup.size)).encloses(setup.get_ok_button().get_global_rect()), "試戦を始めるボタンが窓に収まる")
		if OS.get_cmdline_user_args().size() >= 2:
			leader.show_popup()
			await process_frame
	await _capture("trial")
	setup.queue_free()
	await process_frame


# 普段の人材選択と出撃先のクリックから確認を開く。
func _strategy() -> void:
	var bridge := root.get_node("Bridge")
	bridge.settings["auto_battle_default"] = false
	bridge.core = StrategyData.make_core()
	bridge.core.new_game(42)
	bridge.core.turn_index = bridge.core.turn_order.find(bridge.core.player_faction())
	var ui: Control = load("res://scenes/strategy.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	var core = ui.core
	var fid: String = core.player_faction()
	var selected_id := ""
	var target := ""
	for p: Dictionary in core.faction_persons(fid):
		for bid: String in core.base_order:
			if core.can_attack([p.id], bid).is_empty() and not core.persons_in(bid).is_empty():
				selected_id = p.id
				target = bid
				break
		if not target.is_empty():
			break
	if target.is_empty():
		_check(false, "戦略画面で守備隊のいる出撃先を選べる")
		ui.queue_free()
		return
	ui.on_map_click(ui.base_pos(core.persons[selected_id].base), MOUSE_BUTTON_LEFT)
	for i: int in ui.person_list.item_count:
		if ui.person_list.get_item_metadata(i) == selected_id:
			_check(ui.person_list.get_item_icon(i) != null, "拠点の人材選択にチップ")
			ui.person_list.select(i)
			ui.person_list.multi_selected.emit(i, true)
			break
	await process_frame
	await _capture("selection")
	_check(not ui.buttons.attack.disabled, "プレイヤーの人材を選ぶと出撃ボタンを押せる")
	ui.buttons.attack.pressed.emit()
	ui.on_map_click(ui.base_pos(target), MOUSE_BUTTON_LEFT)
	await process_frame
	await process_frame
	var scroll := ui.dialog.find_child("SortieSquads", true, false) as ScrollContainer if ui.dialog != null else null
	var has_texture := false
	var has_count := false
	var compact := true
	var columns := scroll.get_node_or_null("SortieSquadColumns") if scroll != null else null
	if columns != null:
		for chip: TextureRect in columns.find_children("*", "TextureRect", true, false):
			has_texture = has_texture or chip.texture != null
			compact = compact and is_equal_approx(chip.size.x, chip.size.y)
		for label: Label in columns.find_children("*", "Label", true, false):
			has_count = has_count or label.text.begins_with("×")
	_check(has_texture and has_count, "普段の出撃操作で確認一覧にチップと兵数")
	_check(scroll != null and compact, "出撃確認のチップは正方形の枠に収まる")
	if ui.dialog != null:
		var stop: Button
		for button: Button in ui.dialog.find_children("*", "Button", true, false):
			if button.text == "やめる":
				stop = button
				break
		if stop != null:
			stop.pressed.emit()
	var attack: Dictionary = core.make_attack([selected_id], target)
	var base_attacker: Dictionary = core.persons[selected_id].duplicate(true)
	for i in 38:
		var pid := "fixture_%d" % i
		var person := base_attacker.duplicate(true)
		person.id = pid
		person.name = "確認用の人材 %d" % (i + 1)
		if i == 0:
			person.troops = 0
		core.persons[pid] = person
		attack.attackers.append(pid)
	ui._open_battle_dialog(attack, "attack")
	await process_frame
	await process_frame
	scroll = ui.dialog.find_child("SortieSquads", true, false) as ScrollContainer
	if scroll != null:
		var bar := scroll.get_v_scroll_bar()
		scroll.scroll_vertical = int(bar.max_value)
		_check(bar.visible and scroll.scroll_vertical > 0, "多数の部隊は縦にスクロールできる")
		_check(Rect2(Vector2.ZERO, ui.size).encloses(ui.dialog.get_rect()), "多数の部隊でも確認と操作が画面内に収まる")
		var zero := false
		for label: Label in scroll.find_children("*", "Label", true, false):
			zero = zero or "兵 0人" in label.text
		_check(zero, "兵0人は文字で確認できる")
		scroll.scroll_vertical = 0
	else:
		_check(false, "多数の部隊の確認にスクロール欄がある")
	await _capture("sortie")
	ui.queue_free()
	await process_frame


# 条件を数え、失敗した表示だけを出す。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)


# 出力先を指定した画面試験で、同じ画面を1枚だけ保存する。
func _capture(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var dims := args[0].split("x")
	_check(image.get_size() == Vector2i(int(dims[0]), int(dims[1])), "指定した画面サイズで描画 " + label)
	_check(image.save_png(args[1].path_join(label + "_" + args[0] + ".png")) == OK, "画面を保存 " + label)
