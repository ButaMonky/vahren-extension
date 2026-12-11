# 通常の作品検査と移設した作品の読込で、壊れた動きと部品画像の修復を確かめる。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const SCENARIO := "シナリオ.json"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 試験専用のデータだけを作り、作者側と移設側の両方で修復する。
func _run() -> void:
	var folder := ProjectSettings.globalize_path("user://damaged-motion-assets-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(folder)
	var bad_doc := folder.path_join("broken.json")
	var bad_image := folder.path_join("broken.png")
	var good_image := folder.path_join("good.png")
	var working_rig := folder.path_join("working.json")
	var damaged_rig := folder.path_join("damaged.json")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.GREEN)
	_check(image.save_png(good_image) == OK, "選び直す有効な自作PNGを用意")
	_write(bad_doc, "{}")
	_write(bad_image, "PNGではない内容")
	_make_rig(working_rig, good_image)
	_make_rig(damaged_rig, bad_image)

	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	var first: Dictionary = doc.data.persons[0]
	var second: Dictionary = doc.data.persons[1]
	first.leader_motion = bad_doc
	second.leader_motion = damaged_rig
	var source_revision := FileAccess.get_sha256(damaged_rig)
	var original := folder.path_join("source-out")
	_check(doc.export_portable(original) != OK, "まず壊れた動き文書を含む配布を拒否")
	var issue := _issue(doc, first.id)
	if _check(issue.get("kind") == "rig" and not issue.has("rig_slot"), "作品検査で人材が使う壊れた動き文書を表示"):
		_check(doc.repair_asset(issue, working_rig), "動き全体を既存の素材選択で修復")
	else:
		first.leader_motion = working_rig

	_check(doc.export_portable(folder.path_join("blocked")) != OK, "壊れた部品PNGだけ残っていても配布を拒否")
	issue = _issue(doc, second.id)
	if _check(issue.get("kind") == "image" and issue.has("rig_slot") and issue.label.contains("左腕"),
			"作品検査で人材の壊れた部品PNGと部品名を表示"):
		_check(doc.repair_asset(issue, good_image), "同じ使用欄の部品を既存の画像選択で修復")
	else:
		second.leader_motion = working_rig
	_check(_issue(doc, first.id).is_empty() and _issue(doc, second.id).is_empty()
		and FileAccess.get_sha256(damaged_rig) == source_revision and FileAccess.file_exists(bad_image),
		"再検査で指摘が消え、作者の元の動きと画像は残る")

	var bundled := folder.path_join("bundled")
	if _check(doc.export_portable(bundled) == OK, "修復後の配布が成功"):
		_test_portable(folder, bundled, working_rig, good_image)
	_test_embedded(folder, working_rig, good_image)
	_test_stale(folder, bad_image, good_image)
	var builtin := Document.new()
	builtin.data = Loader.load_json("res://data/strategy/city_workshop.json")
	builtin.data.persons[0].leader_motion = "res://data/terrains.json"
	_check(not _issue(builtin, builtin.data.persons[0].id).is_empty()
		and builtin.export_portable(folder.path_join("builtin-invalid")) != OK,
		"ゲーム本体の有効なJSONでも、動きとして読めなければ配布を拒否")
	print("壊れた動きと部品画像　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 開いた後の破損、修復用読込、修復版の再配布と厳格読込を調べる。
func _test_portable(folder: String, package: String, working_rig: String, good_image: String) -> void:
	var path := package.path_join(SCENARIO)
	var opened := Document.new()
	if not _check(opened.open(path) == OK, "修復した配布版を厳格に再読込"):
		return
	var doc_path: String = opened.data.persons[0].leader_motion
	var old_doc := FileAccess.get_file_as_string(doc_path)
	_write(doc_path, "{}")
	_check(opened.export_portable(folder.path_join("blocked-after-open")) != OK, "開いた後に動き文書が壊れても再配布を拒否")
	_check(Document.new().open(path) != OK, "配布後に壊れた動きJSONは厳格読込で拒否")
	var repair := Document.new()
	if _check(repair.open_for_editing(path) == OK, "配布後に動きが壊れても修復用に開ける"):
		var row := _issue(repair, opened.data.persons[0].id)
		_check(not row.is_empty() and repair.repair_asset(row, working_rig), "配布先でも壊れた動き全体を選び直せる")
	_write(doc_path, old_doc)
	var movie := Rig.load_file(doc_path)
	var image_path := Rig.image_path(doc_path, movie.parts[0].image)
	_write(image_path, "配布したPNGの破損")
	_check(opened.export_portable(folder.path_join("bad-reexport")) != OK, "開いた後に部品PNGが壊れても再配布を拒否")
	_check(Document.new().open(path) != OK, "配布後に壊れた部品PNGは厳格読込で拒否")
	repair = Document.new()
	if not _check(repair.open_for_editing(path) == OK, "配布先の壊れた部品PNGも修復用に開ける"):
		return
	for person: Dictionary in repair.data.persons:
		var row := _issue(repair, person.id)
		if row.get("kind") == "image":
			_check(repair.repair_asset(row, good_image), "配布先の壊れた部品を使用欄ごとに修復")
	var out := folder.path_join("fixed-portable")
	_check(repair.asset_issues().is_empty() and repair.export_portable(out) == OK
		and Document.new().open(out.path_join(SCENARIO)) == OK, "直した部品で再配布と厳格読込が通る")
	_check(FileAccess.get_file_as_string(image_path) == "配布したPNGの破損", "元の配布版への上書きは行わない")


# 同梱した戦場の演出を開いた後、部品を壊して再配布と修復を確かめる。
func _test_embedded(folder: String, rig_path: String, image: String) -> void:
	var map := BattleMap.blank_dict(24, 18)
	map.gimmicks = ["signal"]
	map.gimmick_scripts = {"signal": {"name":"試験の演出","tracks":[{"type":"cutscene", "shot": {
		"duration":2.0,"tracks":[{"id":"actor","kind":"portrait","start":0.0,"end":2.0,"source":rig_path},
			{"id":"builtin","kind":"portrait","start":0.0,"end":2.0,
				"source":"../../library/共通/motions/workshop_spearman/motion.json"}]}}]}}
	var authored := folder.path_join("embedded-map.json")
	_write(authored, JSON.stringify(map))
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.bases[0].maps.default = authored
	var packed := folder.path_join("embedded")
	var opening := packed.path_join(SCENARIO)
	if not _check(doc.export_portable(packed) == OK and doc.open(opening) == OK, "戦場の演出に同梱した動き付きの作品を開く"):
		print(doc.problem)
		return
	var saved_map: String = doc.data.bases[0].maps.default
	var shipped: Dictionary = Loader.load_json(saved_map)
	var asset: String = shipped.gimmick_scripts.signal.tracks[0].shot.tracks[0].source
	var motion := Rig.image_path(saved_map, asset)
	var part := Rig.image_path(motion, Rig.load_file(motion).parts[0].image)
	var original_motion := FileAccess.get_sha256(motion)
	_write(part, "戦場の演出部品の破損")
	_check(doc.export_portable(folder.path_join("blocked-map")) != OK and Document.new().open(opening) != OK,
		"開いた後に戦場の部品を壊すと再配布と厳格読込を拒否する")
	var repair := Document.new()
	if not _check(repair.open_for_editing(opening) == OK, "欠落のある戦場を修復用に開ける"):
		return
	var issue := {}
	for row: Dictionary in Inspector.inspect(repair.data, repair._portable_root):
		if row.route == "repair_embedded" and row.has("rig_slot"):
			issue = row
			break
	if not _check(not issue.is_empty() and String(issue.label).contains("左腕")
			and repair.repair_embedded_map_asset(issue, image), "作品検査の戦場の演出から、該当部品だけ選び直す"):
		print(repair.problem)
		return
	var out := folder.path_join("fixed-embedded")
	_check(repair.asset_issues().is_empty() and repair.export_portable(out) == OK
		and Document.new().open(out.path_join(SCENARIO)) == OK, "戦場の演出を修復して厳格読込")
	_check(FileAccess.get_sha256(motion) == original_motion and FileAccess.get_file_as_string(part) == "戦場の演出部品の破損",
		"戦場の修復で元の動きや元PNGを書き換えない")


# 同じ画像パスを持つ2部品の並びを外部で変更し、古い候補行で別部品を変えないことを確かめる。
func _test_stale(folder: String, broken: String, replacement: String) -> void:
	var source := folder.path_join("stale.json")
	_make_rig(source, broken)
	var data := Rig.load_file(source)
	data.parts.append({"id":"other", "name":"右腕", "bone":"root", "image":broken})
	_write(source, JSON.stringify(data))
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.events = [{"id":"scene", "name":"試験", "start":"start", "nodes":[
		{"id":"start","kind":"shot","next":"end", "shot":{"duration":2.0,"tracks":[
			{"id":"actor","kind":"portrait","start":0.0,"end":2.0,"source":source}]}},
		{"id":"end","kind":"end","text":""}]}]
	var issues := doc.asset_issues()
	if not _check(issues.size() == 2, "同じ壊れたPNGを参照する演出の2部品を別々に見つける"):
		return
	var stale: Dictionary = issues[0]
	data.parts.reverse()
	_write(source, JSON.stringify(data))
	_check(not doc.repair_asset(stale, replacement) and doc.asset_issues().size() == 2,
		"文書の部品順が変わった後は演出の古い指摘から別の部品を変更しない")


# 正確な使用箇所の行を通常の作品検査から取り出す。
func _issue(doc: Document, id: String) -> Dictionary:
	for row: Dictionary in Inspector.inspect(doc.data, doc._portable_root):
		if row.id == id and row.route == "repair_rig":
			return row
	return {}


# 一つの骨と部品だけの試験用の動き。
func _make_rig(path: String, image: String) -> void:
	_write(path, JSON.stringify({"format":"vahren-motion","version":1,"name":"試験",
		"bones":[{"id":"root"}],"parts":[{"id":"arm","name":"左腕","bone":"root",
		"image":image}],"clips":{}}))


# 試験専用フォルダー内のファイルを書き換える。
func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


# 確認結果をまとめる。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG " + label)
	return ok
