# 人材・兵種・勢力の素材を普段の作品検査から修復し、配布先で読めることを確かめる。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")
const Rig := preload("res://scripts/motion_rig.gd")

var _passed := 0
var _failed := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://project-asset-repair-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	var replacement := _png("replacement.png", Color.BLUE)
	var selected := _png("selected.png", Color.GREEN)
	var rig := _folder.path_join("shared.json")
	var complete := _folder.path_join("complete.json")
	_write_rig(rig, "lost.png")
	_write_rig(complete, "replacement.png")
	var old_rig := FileAccess.get_file_as_string(rig)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var data: Dictionary = editor.doc.data
	var first: Dictionary = data.persons[0]
	var second: Dictionary = data.persons[1]
	first.name = "同名の人材"
	second.name = first.name
	var missing := _folder.path_join("missing.png")
	var damaged := _folder.path_join("damaged.png")
	_write(damaged, "invalid PNG bytes")
	data.map_image = damaged
	data.factions[0].flag = damaged
	data.factions[0].crest = damaged
	var rejected := _folder.path_join("damaged-package")
	_check(editor.doc.export_portable(rejected) != OK and "背景画像" in editor.doc.problem
		and not DirAccess.dir_exists_absolute(rejected), "壊れた背景画像の使用箇所を示して配布を止める")
	first.portraits = {"default": missing}
	second.portraits = {"default": missing}
	first.leader_motion = rig
	second.leader_motion = _folder.path_join("lost-motion.json")
	var unit: Dictionary = Loader.load_json("res://data/units.json").soldier.duplicate(true)
	unit.motion = rig
	data.unit_defs = {"checked_variant": unit}
	first.leader = "checked_variant"
	data.persons.append({"id": "", "name": "旧版の人材", "portraits": {"default": replacement}})
	data.factions.append({"id": "", "name": "旧版の勢力", "neutral": true, "flag": replacement})
	var issues := _project_issues(editor.doc)
	if _check(issues.size() == 18, "通常の検査で背景、旗、紋章、顔、動き、骨部品の欠落をすべて拾う"):
		await _repair(editor, issues, first, second, unit, rig, old_rig, replacement, selected, complete)
	editor.free()
	print("作品の既存素材の修復　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _repair(editor: Control, issues: Array[Dictionary], first: Dictionary, second: Dictionary, unit: Dictionary,
		rig: String, old_rig: String, replacement: String, selected: String, complete: String) -> void:
	var captions := {}
	for issue: Dictionary in issues:
		captions[issue.label] = true
	_check(captions.size() == 18, "表示の同じ人材や部品も一覧で区別する")
	_check(Inspector.category_of(_row(issues, first.id, "default")) == "人材"
		and Inspector.category_of(_row(issues, "checked_variant", "motion")) == "兵種"
		and Inspector.category_of(_row(issues, "", "map_image")) == "地図",
		"地図・人材・兵種の絞り込みで見つかる")
	var stale := _row(issues, second.id, "default")
	var previous: Dictionary = second.portraits
	second.portraits = previous.duplicate(true)
	_check(not editor.doc.repair_asset(stale, replacement), "作り直した顔画像欄を古い診断から更新しない")
	second.portraits = previous
	var rig_issue := _row(issues, first.id, "leader_motion")
	var reordered: Dictionary = JSON.parse_string(old_rig)
	reordered.parts.reverse()
	_write(rig, JSON.stringify(reordered))
	_check(not editor.doc.repair_asset(rig_issue, replacement),
		"同名で同じ欠落先の部品を並べ替えた後は古い指摘から更新しない")
	_write(rig, old_rig)
	await _repair_from_list(editor, _row(issues, first.id, "default"), selected)
	_check(first.portraits.default == selected and second.portraits.default != selected, "同名人材の選んだ顔だけが変わる")
	issues = _project_issues(editor.doc)
	var part := _row(issues, first.id, "leader_motion")
	await _repair_from_list(editor, part, selected)
	_check(first.leader_motion != rig and unit.motion == rig and FileAccess.get_file_as_string(rig) == old_rig,
		"元の動きと共有していた別の兵種を保つ")
	for entry: Dictionary in [{"id": "", "slot": "map_image"},
			{"id": editor.doc.data.factions[0].id, "slot": "flag"},
			{"id": editor.doc.data.factions[0].id, "slot": "crest"}]:
		var damaged := _row(_project_issues(editor.doc), entry.id, entry.slot)
		if _check(damaged.get("image_unreadable", false), "破損した欄を区別する " + entry.slot):
			var chosen := _png("background.png", Color.CYAN) if entry.slot == "map_image" else replacement
			await _repair_from_list(editor, damaged, chosen)
			_check(_row(_project_issues(editor.doc), entry.id, entry.slot).is_empty(),
				"指定した欄だけを直せる " + entry.slot)
	var next := _project_issues(editor.doc)
	for case_issue: Dictionary in next:
		if case_issue.id == first.id and "表情「a/b」" in case_issue.label:
			_check(editor.doc.repair_asset(case_issue, selected), "区切り文字を含む表情の片欄を修復する")
			break
	var copy := Rig.load_file(first.leader_motion)
	_check(_color(Rig.image_path(first.leader_motion, copy.expressions["a/b"].c)) == Color.GREEN
		and not FileAccess.file_exists(Rig.image_path(first.leader_motion, copy.expressions.a["b/c"])),
		"表情名と部品IDを連結すると同じになる別の欄を保つ")
	next = _project_issues(editor.doc)
	for remaining in range(next.size(), 0, -1):
		if next.is_empty():
			break
		var issue: Dictionary = next[0]
		if not _check(editor.doc.repair_asset(issue, complete if issue.kind == "rig" else replacement),
				"残りの素材を修復する " + str(remaining)):
			print(editor.doc.problem)
			break
		next = _project_issues(editor.doc)
	_check(next.is_empty(), "再検査で作品素材の指摘が消える")
	_check(FileAccess.get_file_as_string(_folder.path_join("damaged.png")) == "invalid PNG bytes",
		"元の破損画像は上書きしない")
	_verify_portable(editor.doc, old_rig, rig)


# 普段の検査一覧と修復窓から、人材の顔と動きの部品を置き換える。
func _repair_from_list(editor: Control, wanted: Dictionary, replacement: String) -> void:
	Menu.press_item(editor, "作品の検査…")
	var list := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	for index in list.item_count:
		var issue: Dictionary = list.get_item_metadata(index)
		if Document.Assets.same_use(issue, wanted):
			list.select(index)
			break
	for button: Button in list.get_window().find_children("*", "Button", true, false):
		if button.text == "問題の場所へ":
			button.pressed.emit()
			break
	await process_frame
	await process_frame
	var button := editor.find_child("RepairAssetReplace", true, false) as Button
	if not _check(button != null, "既存の素材選択を開ける"):
		return
	var window := button.get_window()
	button.pressed.emit()
	for chooser: FileDialog in window.find_children("*", "FileDialog", true, false):
		chooser.file_selected.emit(replacement)
		break
	await process_frame
	await process_frame


func _verify_portable(doc, old_rig: String, rig: String) -> void:
	var path := _folder.path_join("fixed.json")
	var reopened := Document.new()
	if not _check(doc.save(path) == OK and reopened.open(path) == OK, "修復版を別名保存して厳格に再読込"):
		print(doc.problem, " ", reopened.problem)
		return
	var output := _folder.path_join("package")
	if not _check(reopened.export_portable(output) == OK, "修復版の素材を同梱して書き出す"):
		print(reopened.problem)
		return
	var moved := _folder.path_join("moved")
	DirAccess.rename_absolute(output, moved)
	_check(FileAccess.get_file_as_string(rig) == old_rig, "元の動きJSONは修復完了後も同一")
	for leaf: String in ["replacement.png", "selected.png", "shared.json", "complete.json", "background.png"]:
		DirAccess.rename_absolute(_folder.path_join(leaf), _folder.path_join(leaf + ".offline"))
	if not _check(reopened.open(moved.path_join("シナリオ.json")) == OK, "元のファイルなしに移設先を厳格に読込"):
		print(reopened.problem)
		return
	var data := reopened.data
	_check(_color(data.persons.back().portraits.default) == Color.BLUE
		and _color(data.factions.back().flag) == Color.BLUE, "IDが空の既存作品の顔と旗も同梱する")
	var person: Dictionary = data.persons[0]
	var motion := Rig.load_file(person.leader_motion)
	_check(_color(person.portraits.default) == Color.GREEN and _color(data.persons[1].portraits.default) == Color.BLUE
		and _color(data.factions[0].flag) == Color.BLUE and _color(data.factions[0].crest) == Color.BLUE
		and _color(data.map_image) == Color.CYAN, "顔・旗・紋章・戦略背景は移設先の素材が使われる")
	_check(not motion.is_empty() and motion.bones[0].id == "root"
		and _color(Rig.image_path(person.leader_motion, motion.parts[0].image)) == Color.GREEN
		and _color(Rig.image_path(person.leader_motion, motion.parts[1].image)) == Color.BLUE
		and _project_issues(reopened).is_empty(), "元の骨と部品の区別を維持し移設先で画像を読める")
	var unit_path: String = data.unit_defs.checked_variant.motion
	var unit_motion := Rig.load_file(unit_path)
	_check(not unit_motion.is_empty()
		and _color(Rig.image_path(unit_path, unit_motion.parts[0].image)) == Color.BLUE
		and _color(Rig.image_path(unit_path, unit_motion.parts[1].image)) == Color.BLUE,
		"同じ元ファイルを使っていた兵種には兵種の差し替え内容が残る")
	var packaged := moved.path_join("シナリオ.json")
	_write(data.map_image, "invalid PNG bytes")
	_check(reopened.open(packaged) != OK and "背景画像" in reopened.problem,
		"配布先で壊れた背景を厳格読込が拒む")
	_check(reopened.open_for_editing(packaged) == OK
		and _row(_project_issues(reopened), "", "map_image").get("image_unreadable", false),
		"同じ配布物を作者用に開き、壊れた背景を再び指摘する")


func _project_issues(doc) -> Array[Dictionary]:
	return Inspector.inspect(doc.data, doc._portable_root).filter(func(row: Dictionary) -> bool:
		return row.route in ["repair_background", "repair_faction", "repair_person_portrait", "repair_rig"] \
			and not row.has("node"))


func _row(rows: Array[Dictionary], id: String, slot: String) -> Dictionary:
	for row: Dictionary in rows:
		if row.id == id and row.slot == slot:
			return row
	return {}


func _write_rig(path: String, image: String) -> void:
	_write(path, JSON.stringify({"format":"vahren-motion", "version":1, "name":"試験の動き",
		"bones":[{"id":"root"}], "parts":[{"id":"c","name":"腕","bone":"root","image":image},
			{"id":"b/c","name":"腕","bone":"root","image":image}], "clips":{},
		"expressions":{"同じ名前":{"c":image}, "a/b":{"c":image}, "a":{"b/c":image}}, "mouths":{"同じ名前":{"c":image}}}))


func _write(path: String, source: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(source)
	file.close()


func _png(name: String, color: Color) -> String:
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var path := _folder.path_join(name)
	image.save_png(path)
	return path


func _color(path: String) -> Color:
	var image := Image.new()
	return image.get_pixel(0,0) if image.load(path) == OK else Color.TRANSPARENT


func _check(ok: bool, message: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG " + message)
	return ok
