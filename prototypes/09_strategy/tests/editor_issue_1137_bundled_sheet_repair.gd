# 同じファイル名を指す別々のコマ画像・配置物の欄を一つずつ修復する。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")
const Gimmicks := preload("res://scripts/gimmick_sprite_assets.gd")
const Objects := preload("res://scripts/object_loop_assets.gd")

var _ok := 0
var _ng := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://sheet-repair-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	var path := _folder.path_join("field.json")
	var original := _fixture()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(original))
	file.close()
	var before := FileAccess.get_sha256(path)
	_png("good.png", 8, Color.RED)
	var green := _png("chosen.png", 8, Color.GREEN)
	var blue := _png("blue.png", 8, Color.BLUE)
	var yellow := _png("yellow.png", 8, Color.YELLOW)
	var purple := _png("purple.png", 8, Color.PURPLE)
	var invalid := _png("wrong-width.png", 7, Color.WHITE)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	editor.doc.data.bases[0].maps.default = path
	_check(Menu.press_item(editor, "作品の検査…"), "通常の作品検査を開く")
	var issues := _sheet_issues(editor.doc)
	if _check(issues.size() == 6, "同名のギミック2本と物のコマ・静止画・接続方向2つを別々に案内する"):
		var messages := {}
		for issue: Dictionary in issues:
			messages[issue.message] = true
		_check(messages.size() == 6, "一覧の文字でも同名のギミックと同じ物の向きを区別する")
		_check(not editor.doc.repair_embedded_map_asset(issues[0], invalid)
			and editor.doc.data.bases[0].maps.default == path, "コマ数と一致しないPNGは戦場を変更せず拒否")
		var stale: Dictionary = issues[0]
		await _repair_first(editor, green)
		_check(not editor.doc.repair_embedded_map_asset(stale, blue), "戦場の修復前に開いた古い行は適用しない")
		issues = _sheet_issues(editor.doc)
		_check(issues.size() == 5, "最初の修復後も、同じ元PNGを使う残り5件は維持")
		for remaining in range(5, 0, -1):
			if issues.is_empty():
				break
			var field: Array = issues[0].sheet_field
			var replacement := blue
			if field.has("links"):
				replacement = yellow if field.back() == "1" else purple
			var replaced: bool = editor.doc.repair_embedded_map_asset(issues[0], replacement)
			_check(replaced, "残りの指定欄を修復する " + str(remaining))
			if not replaced:
				print(editor.doc.problem)
				break
			issues = _sheet_issues(editor.doc)
			_check(issues.size() == remaining - 1 and not issues.any(func(row: Dictionary) -> bool:
				return row.sheet_field == field), "再検査で選んだ欄だけが消える")
		_check(FileAccess.get_sha256(path) == before and not FileAccess.file_exists(_folder.path_join("missing.png")),
			"元地図を書き換えず、元の欠落PNGも別の画像で上書きしない")
		_verify_export(editor.doc)
	editor.free()
	print("戦場の同梱コマ画像と配置物の修復　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _fixture() -> Dictionary:
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop_bridge.json")
	map.gimmicks = ["left", "right"]
	map.gimmick_scripts = {}
	for key: String in map.gimmicks:
		map.gimmick_scripts[key] = {"name":"同名の演出", "tracks":[{"type":"sprite", "anim":"same",
			"sprite_asset":{"sheet":"./missing.png","id":"same","frames":2,"foot":[2, 3]}}]}
	map.gimmick_scripts.left.tracks.append({"type":"cutscene", "shot":{"duration":1.0, "tracks":[
		{"id":"back","kind":"background","start":0.0,"end":1.0,"source":"./good.png"}]}})
	map.objects.append({"id":"tested_flag","x":7,"y":7,"h":0})
	map.objects.append({"id":"tested_copy","x":8,"y":7,"h":0})
	map.object_loop_assets = {"version":1, "objects":{
		"tested_flag":{"definition":{"name":"合図旗","anim":"common","foot":[3, 4]},
			"image":"./missing.png","links":{"1":"./missing.png","2":"./missing.png","3":"./good.png"}},
		"tested_copy":{"definition":{"name":"同じコマを使う旗","anim":"common"},"image":"./good.png"}},
		"clips":{"common":{"id":"common","sheet":"./missing.png","frames":2,"foot":[2, 3],
			"fps":7,"durations_ms":[80,160],"tags":{"待機":[0,1]}}}}
	return map


func _png(name: String, width: int, color: Color) -> String:
	var image := Image.create_empty(width, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var path := _folder.path_join(name)
	image.save_png(path)
	return path


func _sheet_issues(doc) -> Array[Dictionary]:
	return Inspector.inspect(doc.data).filter(func(row: Dictionary) -> bool: return row.has("sheet_field"))


# 普段の検査から同梱素材の選択窓を開き、最初のスプライトを直す。
func _repair_first(editor: Control, path: String) -> void:
	var list := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	for i in list.item_count:
		var issue: Dictionary = list.get_item_metadata(i)
		if issue.get("sheet_field", []).has("left"):
			list.select(i)
			break
	for button: Button in list.get_window().find_children("*", "Button", true, false):
		if button.text == "問題の場所へ":
			button.pressed.emit()
			break
	await process_frame
	await process_frame
	var replace := editor.find_child("RepairAssetReplace", true, false) as Button
	if not _check(replace != null, "通常の選択窓から選んだスプライトを直せる"):
		return
	var window := replace.get_window()
	replace.pressed.emit()
	for chooser: FileDialog in window.find_children("*", "FileDialog", true, false):
		chooser.file_selected.emit(path)
		break
	await process_frame
	await process_frame


func _verify_export(doc) -> void:
	var normal := _folder.path_join("fixed.json")
	var reopened := Document.new()
	_check(doc.save(normal) == OK and reopened.open(normal) == OK, "修復した作品を別名保存して厳格に読み直す")
	var package := _folder.path_join("package")
	if not _check(reopened.export_portable(package) == OK, "完成した戦場の全素材を同梱できる"):
		print(reopened.problem)
		return
	var moved := _folder.path_join("moved")
	DirAccess.rename_absolute(package, moved)
	for leaf: String in ["good.png", "chosen.png", "blue.png", "yellow.png", "purple.png"]:
		DirAccess.rename_absolute(_folder.path_join(leaf), _folder.path_join(leaf + ".offline"))
	if not _check(reopened.open(moved.path_join("シナリオ.json")) == OK, "元素材を読めなくしても配布版を厳格に開く"):
		print(reopened.problem)
		return
	var map_path: String = reopened.data.bases[0].maps.default
	var model: Dictionary = Loader.load_json(map_path)
	var left := Gimmicks.read_sheet(model.gimmick_scripts.left.tracks[0], {}, map_path)
	var right := Gimmicks.read_sheet(model.gimmick_scripts.right.tracks[0], {}, map_path)
	_check(left.get("image") != null and right.get("image") != null
		and left.image.get_pixel(0, 0).is_equal_approx(Color.GREEN)
		and right.image.get_pixel(0, 0).is_equal_approx(Color.BLUE)
		and left.frames == 2 and left.foot == Vector2(2, 3), "同名の別コマ画像とコマ数・足元が持ち運べる")
	var bundled := Objects.read_map(model, map_path)
	var object: Dictionary = bundled.definitions.get("tested_flag", {})
	var clip: Dictionary = bundled.clips.get("common", {})
	_check(bundled.issues.is_empty() and clip.get("_img") != null and clip._img.get_pixel(0, 0).is_equal_approx(Color.BLUE)
		and clip.frames == 2 and clip.fps == 7 and clip.foot == [2.0, 3.0]
		and clip.durations_ms == [80.0, 160.0] and clip.tags == {"待機":[0.0,1.0]}, "共有コマの画像・足元・速度・区間を保つ")
	_check(object.get("_img") != null and object._img.get_pixel(0,0).is_equal_approx(Color.BLUE)
		and object.get("_link_img", {}).size() == 3 and object._link_img[1].get_pixel(0,0).is_equal_approx(Color.YELLOW)
		and object._link_img[2].get_pixel(0,0).is_equal_approx(Color.PURPLE)
		and object._link_img[3].get_pixel(0,0).is_equal_approx(Color.RED), "静止画と接続絵を別々に持ち運び正常だった向きも保持")


func _check(ok: bool, message: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG " + message)
	return ok
