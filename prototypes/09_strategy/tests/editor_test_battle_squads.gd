# 試験戦闘の編成の後半（#589）：部隊を足す・外す・人数と空き・前回の編成を覚える。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Setup := preload("res://scripts/editor/test_battle_setup.gd")
const REMEMBER := "user://test_battle_setup.cfg"

var passed := 0
var failed := 0


func check(label: String, ok: bool) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var had := FileAccess.file_exists(REMEMBER)
	var previous := FileAccess.get_file_as_bytes(REMEMBER) if had else PackedByteArray()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(REMEMBER))
	var units := Loader.units_for({})
	# 読み込み側：追加部隊は先頭2部隊のあとに並ぶ。
	var stage := Loader.test_battle_stage({"attack_dir": "east", "teams": [
		{"leader": "soldier", "troop": "soldier", "count": 2}, {"leader": "soldier", "troop": "soldier", "count": 1}],
		"extra_squads": [{"team": 0, "leader": "soldier", "troop": "soldier", "count": 4}]}, units)
	check("追加の部隊を通常戦闘の部隊にする", stage.problem.is_empty() and stage.squads.size() == 3
		and stage.squads[2].team == 0 and stage.squads[2].troops[0].count == 4)
	var bad := Loader.test_battle_stage({"attack_dir": "east", "teams": [
		{"leader": "soldier", "troop": "soldier", "count": 2}, {"leader": "soldier", "troop": "soldier", "count": 1}],
		"extra_squads": [{"team": 3, "leader": "soldier", "troop": "soldier", "count": 4}]}, units)
	check("陣営が正しくない追加の部隊は知らせる", not bad.problem.is_empty())
	var old := Loader.test_battle_stage({"attack_dir": "east", "teams": [
		{"leader": "soldier", "troop": "soldier", "count": 2}, {"leader": "soldier", "troop": "soldier", "count": 1}]}, units)
	check("追加の部隊がない従来の指定もそのまま", old.problem.is_empty() and old.squads.size() == 2)
	var fractional := Loader.test_battle_stage({"attack_dir": "east", "teams": [
		{"leader": "soldier", "troop": "soldier", "count": 2}, {"leader": "soldier", "troop": "soldier", "count": 1}],
		"extra_squads": [{"team": 0.5, "leader": "soldier", "troop": "soldier", "count": 4}]}, units)
	check("陣営が小数なら切り捨てずに知らせる", not fractional.problem.is_empty())
	# 狭い配置区域（8×1マス）に隊長だけの攻め3部隊：先頭が重なるので始めない。
	var base := Loader.load_all()
	var narrow_data := Map.blank_dict(30, 20)
	narrow_data.deploy = [{"team": 0, "role": "attack", "dir": "west", "name": "", "hold": false, "rect": [[2, 4], [9, 4]]},
		{"team": 1, "role": "defend", "dir": "any", "name": "", "hold": false, "rect": [[18, 4], [27, 15]]}]
	var narrow := Map.new()
	narrow.setup(narrow_data, base.terrains, base.rules, base.objects)
	var tight := Setup.new()
	tight.map = narrow
	tight.units = units
	tight.launch = func(_setup: Dictionary) -> bool: return true
	root.add_child(tight)
	tight.popup_centered()
	await process_frame
	tight._direction.select(0)
	tight._direction.item_selected.emit(0)
	tight._teams[0].count.value = 0
	tight.add_squad(0, "soldier", "soldier", 0)
	tight.add_squad(0, "soldier", "soldier", 0)
	var tight_status := tight.find_child("TrialRosterStatus", true, false) as Label
	check("狭い区域で部隊の先頭が重なるなら始めず、広げる・減らす案内を出す", tight.get_ok_button().disabled
		and tight_status.text.contains("重なります"))
	tight.queue_free()
	await process_frame
	# 画面側。
	var data := Map.blank_dict(30, 20)
	data.deploy = [{"team": 0, "role": "attack", "dir": "east", "name": "", "hold": true, "rect": [[20, 4], [27, 15]]},
		{"team": 1, "role": "defend", "dir": "any", "name": "", "hold": true, "rect": [[2, 4], [9, 15]]}]
	var map := Map.new()
	map.setup(data, base.terrains, base.rules, base.objects)
	var launched := []
	var dialog := Setup.new()
	dialog.map = map
	dialog.units = units
	dialog.launch = func(setup: Dictionary) -> bool:
		launched.append(setup)
		return true
	root.add_child(dialog)
	dialog.popup_centered()
	await process_frame
	var add := dialog.find_child("TrialAddAttack", true, false) as Button
	var totals := dialog.find_child("TrialRosterTotals", true, false) as Label
	check("攻め・守りに部隊を足すボタンがある", add != null and dialog.find_child("TrialAddDefend", true, false) != null)
	add.pressed.emit()
	await process_frame
	check("部隊を足すと行が増え、人数に入る", dialog._extras.size() == 1 and totals.text.begins_with("攻め 8人"))
	var row: Node = dialog._extras[0].row
	(row.find_child("Count", true, false) as SpinBox).value = 6
	check("足した部隊の兵数を変えると人数が変わる", totals.text.begins_with("攻め 11人"))
	(row.find_child("Remove", true, false) as Button).pressed.emit()
	await process_frame
	check("「×」で部隊を外せる", dialog._extras.is_empty() and totals.text.begins_with("攻め 4人"))
	dialog.add_squad(1, "soldier", "soldier", 5)
	for i in 6:
		dialog.add_squad(0)
	check("部隊は決まった数まで、超えると足すボタンを押せない", dialog._extras.size() == Loader.TEST_BATTLE_MAX_EXTRA and add.disabled)
	while dialog._extras.size() > 1:
		var last: Dictionary = dialog._extras.back()
		(last.row.find_child("Remove", true, false) as Button).pressed.emit()
	await process_frame
	dialog.get_ok_button().pressed.emit()
	await process_frame
	check("開始すると追加の部隊も渡す", launched.size() == 1 and launched[0].get("extra_squads", []).size() == 1
		and launched[0].extra_squads[0].team == 1 and launched[0].extra_squads[0].count == 5)
	# 次に開くと前回の編成になる。
	var again := Setup.new()
	again.map = map
	again.units = units
	again.launch = func(_setup: Dictionary) -> bool: return true
	root.add_child(again)
	again.popup_centered()
	await process_frame
	check("次に開くと前回の追加の部隊が戻る", again._extras.size() == 1 and again._extras[0].team == 1
		and int(again._extras[0].count.value) == 5)
	again.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(REMEMBER))
	if had:
		var file := FileAccess.open(REMEMBER, FileAccess.WRITE)
		file.store_buffer(previous)
		file.close()
	print("試験戦闘の部隊の追加　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
