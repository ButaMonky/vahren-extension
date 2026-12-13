# #1761 作品の兵種に自分のチップ画像を使う。検査・作品の書き出しと開き直し・戦闘の画面で読めることを確かめる。
# 使い方：godot --headless --path . --script res://tests/check_unit_chip_image.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const CITY := "res://data/strategy/city_workshop.json"

var passed := 0
var failed := 0


func _initialize() -> void:
	var temp := ProjectSettings.globalize_path("user://unit-chip-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp.path_join("絵"))
	var png := temp.path_join("絵").path_join("own_knight.png")
	var picture := Image.create_empty(40, 48, false, Image.FORMAT_RGBA8)
	picture.fill(Color(0.8, 0.2, 0.4, 1.0))
	picture.save_png(png)
	_shape(png)
	_round_trip(temp, png)
	_remove_tree(temp)
	print("check_unit_chip_image: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func own_chip(path: String) -> Dictionary:
	return {"image": path, "w": 40, "h": 48, "foot_x": 20, "foot_y": 46}


func _shape(png: String) -> void:
	_check(Document.own_chip_ok(own_chip(png)), "作品の PNG・大きさ・足元の点があれば通る")
	_check(not Document.own_chip_ok(own_chip("res://assets/chips/soldier_0.png")), "本体の res:// の絵は自分のチップにしない")
	_check(not Document.own_chip_ok(own_chip(png.replace(".png", "_%d.png"))), "陣営ごとの %d の絵は自分のチップにしない")
	_check(not Document.own_chip_ok(own_chip(png.replace(".png", ".jpg"))), "PNG だけ")
	var big := own_chip(png)
	big.w = 1000
	_check(not Document.own_chip_ok(big), "大きすぎる絵は断る")
	var no_foot := own_chip(png)
	no_foot.erase("foot_y")
	_check(not Document.own_chip_ok(no_foot), "足元の点が無ければ断る")
	_check(TilesetRes.load_png(String(own_chip(png).image).replace("%d", "1")).get_size() == Vector2i(40, 48),
		"戦闘の画面は %d の無い絵を両方の陣営で読む")


func _scenario(png: String) -> Dictionary:
	var scenario: Dictionary = Loader.load_json(CITY)
	var stock: Dictionary = Loader.load_json("res://data/units.json")
	var knight: Dictionary = stock.soldier.duplicate(true)
	knight.name = "自分の絵の騎士"
	knight.chip = own_chip(png)
	scenario["unit_defs"] = {"own_knight": knight}
	return scenario


func _round_trip(temp: String, png: String) -> void:
	var scenario := _scenario(png)
	_check(Document.validate(scenario).is_empty(), "自分のチップの兵種のある作品は検査を通る（%s）" % Document.validate(scenario))
	var bad := _scenario(png)
	bad.unit_defs.own_knight.chip.w = -3
	_check(not Document.validate(bad).is_empty(), "大きさが変なら検査で止める")
	var doc := Document.new()
	doc.data = scenario
	var folder := temp.path_join("作品")
	if not _check(doc.export_portable(folder) == OK, "作品を書き出せる（%s）" % doc.problem):
		return
	var saved: Dictionary = Loader.load_json(folder.path_join(Assets.FILE_NAME))
	var stored := String(saved.get("unit_defs", {}).get("own_knight", {}).get("chip", {}).get("image", ""))
	_check(stored.begins_with(Assets.PREFIX), "書き出した作品では、チップは作品の assets を指す（%s）" % stored)
	_check(FileAccess.file_exists(folder.path_join(stored.trim_prefix("./"))), "チップの画像が assets にコピーされる")
	var opened := Document.new()
	if not _check(opened.open(folder.path_join(Assets.FILE_NAME)) == OK, "書き出した作品を開き直せる（%s）" % opened.problem):
		return
	var path := String(opened.data.unit_defs.own_knight.chip.image)
	_check(path.is_absolute_path() and FileAccess.file_exists(path), "開くとチップは作品フォルダーの画像を指す（%s）" % path)
	DirAccess.remove_absolute(folder.path_join(stored.trim_prefix("./")))
	var broken := Document.new()
	_check(broken.open(folder.path_join(Assets.FILE_NAME)) != OK and broken.problem.contains(stored), "画像が消えた作品は、見つからない素材として開かない（%s）" % broken.problem)


func _remove_tree(path: String) -> void:
	for leaf in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(leaf))
	for dir in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(dir))
	DirAccess.remove_absolute(path)
