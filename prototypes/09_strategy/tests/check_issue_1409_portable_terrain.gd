# 配布した作者の地形を、移設した作品の通常戦闘・保存・修復で確かめる。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Store := preload("res://scripts/terrain_world.gd")
const Library := preload("res://scripts/library.gd")
const Loader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")

const Terrain := Loader.TerrainAssets
const Sprites := preload("res://scripts/gimmick_sprite_assets.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Fight := preload("res://scripts/strategy/strategy_battle.gd")
const TileSheet := preload("res://scripts/tile_sheet.gd")

const TILE := "audit_portable_terrain"
const AUTHOR_COLOR := Color("#31c95e")
const SECOND_COLOR := Color("#f0ba40")
const OTHER_COLOR := Color("#ce3680")

var _author_world := ""
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := ProjectSettings.globalize_path("user://terrain-transfer-%d" % OS.get_process_id())
	var world := "terrain_transfer_audit_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var local_world := ProjectSettings.globalize_path(Library.ROOT).path_join(world)
	_author_world = local_world
	var parked := folder.path_join("author-library")
	DirAccess.make_dir_recursive_absolute(parked.path_join("tiles"))
	if not _check(not DirAccess.dir_exists_absolute(local_world), "試験専用の新しい世界名を使う"):
		quit(1)
		return
	if not _check(_set_world(world, local_world, 37, AUTHOR_COLOR), "共通の草地を上書きする独自タイルと移動費を登録"):
		quit(1)
		return
	var authored := folder.path_join("authored.json")
	var battle_map := BattleMap.blank_dict(32, 24)
	battle_map.world = world
	_write(authored, battle_map)
	var original := FileAccess.get_sha256(authored)
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.bases[0].maps.default = authored
	var author := await _battle(authored)
	print("AUTHOR=", JSON.stringify(author))
	_check(author.cost == 37 and author.tile == TILE and author.color == AUTHOR_COLOR.to_html(false),
		"作者の通常戦闘で独自の移動費とタイルを確認")
	var second_path := folder.path_join("second.json")
	var second := BattleMap.blank_dict(32, 24, "移設試験の二枚目", "audit_old")
	second.world = world
	second.terrain_overrides = {"audit_old": {"cost": 51}}
	_check(_set_world(world, local_world, 53, SECOND_COLOR), "二枚目の作者のPNGを別の色に変更")
	var authored_second := Terrain.plan_map(second, second_path)
	if not _check(authored_second.problem == "" and Sprites.write_sheets(authored_second.sheets, second_path).is_empty(),
			"同じ世界名を持つ別の戦場に、独自地形と改名対応を保存できる"):
		print(authored_second.problem)
		_finish()
		return
	_write(second_path, second)
	_check(_set_world(world, local_world, 37, AUTHOR_COLOR), "一枚目の作者の世界設定を戻す")
	doc.data.bases[1].maps.default = authored
	doc.data.bases[1].battle_map_switch = {"map": second_path, "after_sec": 1.0}
	_check_author_diagnostics(doc, local_world)
	var out := folder.path_join("out")
	if not _check(doc.export_portable(out) == OK, "既存の作品書き出しで成功になる"):
		print(doc.problem)
		quit(1)
		return
	var received := folder.path_join("received")
	_check(DirAccess.rename_absolute(out, received) == OK, "書き出した作品を別のフォルダーに移動")
	for rel in ["terrains.json", "library.json", "tiles/local.png"]:
		_check(DirAccess.rename_absolute(local_world.path_join(rel), parked.path_join(rel)) == OK,
			"作者側の試験用ファイルを退避 " + rel)
	_check(FileAccess.get_sha256(authored) == original and DirAccess.rename_absolute(authored, authored + ".offline") == OK,
		"書き出しで元地図は変わらず、元の場所から読めない")
	var target := Document.new()
	if not _check(target.open(received.path_join("シナリオ.json")) == OK, "移設した作品は厳格読込でも成功する"):
		print(target.problem)
		quit(1)
		return
	var portable: String = target.data.bases[0].maps.default
	var no_world := await _battle(portable)
	print("NO_AUTHOR_LIBRARY=", JSON.stringify(no_world))
	_check(no_world == author,
		"受取側に独自世界がなくても作者の移動費と絵を使う")
	_check(_set_world(world, local_world, 81, OTHER_COLOR), "受取側に同名だが別内容の世界を設置する")
	var conflicting := await _battle(portable)
	print("SAME_NAME_LOCAL_LIBRARY=", JSON.stringify(conflicting))
	_check(conflicting == author,
		"受取側に同名の別素材があっても作者の移動費と絵を使う")
	_check(FileAccess.get_sha256(authored + ".offline") == original, "元地図は最後まで同じバイトのまま")
	await _check_editor(portable, folder)
	await _check_switch_and_resume(target, received.path_join("シナリオ.json"))
	_check_repair(target, received.path_join("シナリオ.json"), portable, parked.path_join("tiles/local.png"), folder)
	_finish()


# 試験専用の世界フォルダーに作成したファイルだけを片づける。
func _finish() -> void:
	for rel in ["terrains.json", "library.json", "tiles/local.png", "tiles"]:
		DirAccess.remove_absolute(_author_world.path_join(rel))
	DirAccess.remove_absolute(_author_world)
	print("独自地形移設　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _set_world(world: String, folder: String, cost: int, color: Color) -> bool:
	if DirAccess.make_dir_recursive_absolute(folder.path_join("tiles")) != OK:
		return false
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	if TileSheet.make(image).save_png(folder.path_join("tiles/local.png")) != OK:
		return false
	_write(folder.path_join("library.json"), {"tiles": {TILE: {"name":"移設の試験タイル",
		"image":"tiles/local.png", "above":"grass", "terrains":["grass"]}}})
	if Store.save(world, "grass", {"name":"監査用の草地", "tile":TILE, "cost":cost}) != "":
		return false
	if Store.save(world, "audit_new", {"name":"試験の浅瀬", "tile":TILE, "cost":43, "effects": ["wet"]}) != "":
		return false
	var defs: Dictionary = Loader.load_json(folder.path_join("terrains.json"))
	defs.renamed_ids = {"audit_old": "audit_new"}
	_write(folder.path_join("terrains.json"), defs)
	return true


func _battle(path: String) -> Dictionary:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage":{"map":path,"_attack_team":0,"_seed":711,
		"sides":{"0":{"role":"attack","dir":"west"},"1":{"role":"defend"}},
		"squads":[{"team":0,"leader":"soldier","x":7,"y":7,"facing":[1,0],"troops":[],"hold":true},
			{"team":1,"leader":"soldier","x":20,"y":14,"facing":[-1,0],"troops":[],"hold":true}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	return _sample(battle, "grass")


# 戦闘の設定と実際に選ばれた描画タイルを照合する。
func _sample(battle, terrain_id: String) -> Dictionary:
	var index: int = battle.tileset.layer_of(terrain_id)
	var pixels: Image = battle.tileset.layer_tiles[index][15]
	var props: Array = battle.sim.cell_props(0)
	var info := {"passable": props[0], "cost": props[1], "effects": props[2], "tile":battle.tileset.layer_ids[index],
		"color":pixels.get_pixel(16,8).to_html(false)}
	return info


# 作者の登録したPNGが消えたら、配布前の検査に実際の使用拠点を出す。
func _check_author_diagnostics(doc: Document, library: String) -> void:
	var source := library.path_join("tiles/local.png")
	var hidden := source + ".offline"
	if not _check(DirAccess.rename_absolute(source, hidden) == OK, "作者の試験PNGを一時退避"):
		return
	var issues := doc.asset_issues()
	_check(issues.any(func(issue: Dictionary) -> bool:
		return String(issue.label).contains("workshop_west") and String(issue.label).contains(TILE)),
		"配布前の作品検査でも拠点と欠落した地形タイルが分かる")
	DirAccess.rename_absolute(hidden, source)


# 別のフォルダーに保存し、自動保存とゲーム用地図にも同じタイルが残ることを確かめる。
func _check_editor(path: String, folder: String) -> void:
	var editor := preload("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	if not _check(editor._read_tab(path, false) >= 0, "移設した地図をマップエディターで開ける"):
		editor.free()
		return
	var work_dir := folder.path_join("editor")
	DirAccess.make_dir_recursive_absolute(work_dir)
	var work := work_dir.path_join("受取側.work.json")
	var exported := work_dir.path_join("ゲーム用.json")
	var saved: bool = editor._save(work)
	_check(saved and editor.map.terrain_asset_model().get(Terrain.ORIGIN) == work,
		"別名保存後は開いているタブでも新しい場所のタイルを使う")
	if _check(saved and editor._read_tab(work, true) >= 0, "別フォルダーへの作業保存と開き直し"):
		var model: Dictionary = Loader.load_json(work)
		var tile: String = model[Terrain.FIELD].tiles[0].image
		_check(not model.has(Terrain.ORIGIN) and FileAccess.file_exists(work_dir.path_join(tile.trim_prefix("./")))
			and editor.map.terrain_defs.grass.move_cost == 37 and _edit_color(editor) == AUTHOR_COLOR,
			"作業保存に作者のタイルを添え、開き直した地図の描画と地形定義に使う")
	if _check(editor._export_map(exported), "移設した地図をマップエディターから再書き出し"):
		_check(Document.Assets.new().replacement_map_problem(exported).is_empty(),
			"再書き出ししたゲーム用地図と同梱PNGが作品の検査を通る")
	var rename := preload("res://scripts/editor/terrain_rename.gd").plan(editor,
		editor.map.world, "grass", "audit_local_grass", editor.map.terrain_defs.grass)
	var packaged_path := ProjectSettings.globalize_path(path).simplify_path()
	if OS.get_name() == "Windows":
		packaged_path = packaged_path.to_lower()
	_check(rename.get("error", "").is_empty() and not rename.files.has(packaged_path) and rename.tabs.is_empty(),
		"同名のローカル世界を改名しても移設した地図やタブは変更対象にならない")
	var bundled_tab: int = editor.doc_i
	editor.dirty = true
	editor.new_tab(16, 16)
	editor.autosave.capture()
	editor.switch_tab(bundled_tab)
	_check(_edit_color(editor) == AUTHOR_COLOR and editor.map.terrain_defs.grass.move_cost == 37,
		"別のタブに移って戻っても同梱した地形とタイルを保持する")
	while editor.autosave.worker != null:
		await process_frame
	var backup := ""
	for leaf: String in DirAccess.get_files_at(editor.autosave.directory):
		if leaf.ends_with(".work.json"):
			backup = editor.autosave.directory.path_join(leaf)
			break
	if _check(not backup.is_empty() and editor._read_tab(backup, true) >= 0, "自動保存から移設した地図の編集を復元"):
		_check(_edit_color(editor) == AUTHOR_COLOR and editor.map.terrain_defs.grass.move_cost == 37,
			"復元先の地図も同梱したタイルと定義を使う")
	editor.free()


# エディターの地形描画に実際に使うタイルの中央を読む。
func _edit_color(editor: Node) -> Color:
	var index: int = editor.tileset.layer_of("grass")
	var image: Image = editor.tileset.layer_tiles[index][15]
	return image.get_pixel(16, 8)


# 通常出撃で切り替え、F5と「続きから」が使う保存枠で初期と切替後を復元する。
func _check_switch_and_resume(doc: Document, scenario_path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.core = Strategy.make_core(doc.data)
	bridge.core.new_game(711)
	bridge.core.portable_work = Document.Assets.portable_identity(scenario_path)
	var people: Array = bridge.core.bases["workshop_west"].members if bridge.core.bases["workshop_west"].has("members") else []
	if people.is_empty():
		for id: String in bridge.core.persons:
			if bridge.core.persons[id].get("base") == "workshop_west":
				people.append(id)
	if not _check(not people.is_empty(), "通常出撃の部隊がいる"):
		return
	var attack: Dictionary = bridge.core.make_attack([people[0]], "workshop_city")
	if not _check(not attack.is_empty(), "移設した作品の拠点に通常出撃できる"):
		return
	var stage := Fight.build_stage(bridge.core, attack, "attack")
	bridge.battle_request = {"attack": attack, "stage": stage}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	for phase: int in 2:
		if phase == 1:
			for i: int in 100:
				if battle.sim.map_switches == 1:
					break
				battle.sim.step()
			battle._rebuild_after_switch()
			var info := _sample(battle, "audit_new")
			_check(battle.sim.map_switches == 1 and battle.sim.map.name == "移設試験の二枚目"
				and battle.sim.map.terrain[0] == "audit_new" and info.passable == 1 and info.cost == 51 and info.effects != 0 and info.color == SECOND_COLOR.to_html(false)
				and battle.sim.map.terrain_defs.audit_new.effects[0].id == "wet",
				"切替先の独自ID・改名・上書き移動費・絵・地形効果が有効")
		var terrain_id := "grass" if phase == 0 else "audit_new"
		var before := _sample(battle, terrain_id)
		var tick: int = battle.sim.tick
		battle._save_battle(false)
		bridge.core = null
		bridge.restored_battle.clear()
		if not _check(bridge.load_game(0, scenario_path), "移設先で切替回数%dの戦闘を再開できる" % phase):
			print(bridge.load_problem)
			return
		change_scene_to_file("res://scenes/main.tscn")
		await scene_changed
		battle = current_scene
		battle.set_process(false)
		_check(battle.sim.tick == tick and battle.sim.map_switches == phase and _sample(battle, terrain_id) == before,
			"再開した刻み・戦場・移動費・タイルが保存前と一致")


# 同梱PNGの欠落を検出し、修復版だけを変えて別の場所へ書き出す。
func _check_repair(doc: Document, scenario_path: String, map_path: String, replacement: String, folder: String) -> void:
	var model: Dictionary = Loader.load_json(map_path)
	var tile_path: String = model[Terrain.FIELD].tiles[0].image
	var png_path := map_path.get_base_dir().path_join(tile_path.trim_prefix("./"))
	var saved := png_path + ".offline"
	if not _check(DirAccess.rename_absolute(png_path, saved) == OK, "同梱した試験PNGを退避"):
		return
	_check(Document.new().open(scenario_path) != OK, "通常の作品読込で欠落PNGを拒否")
	_check(doc.export_portable(folder.path_join("missing")) != OK, "開いた後にPNGが消えても再配布を拒否")
	# 同じ戦場を指す複数の拠点も一緒に修復する。
	var repair := Document.new()
	if _check(repair.open_for_editing(scenario_path) == OK, "欠落した作品を修復として開ける"):
		for i: int in 4:
			var issues := repair.asset_issues()
			if issues.is_empty():
				break
			var issue: Dictionary = issues[0]
			if not _check(String(issue.label).contains("地形タイル") and repair.repair_embedded_map_asset(issue, replacement, true),
					"地形の使用箇所を見つけてPNGを差し替えられる"):
				print(repair.problem, issue)
				break
		var out := folder.path_join("repaired")
		_check(repair.asset_issues().is_empty() and repair.export_portable(out) == OK
			and Document.new().open(out.path_join("シナリオ.json")) == OK,
			"修復済みの別作品は厳格読込を通る")
	_check(not FileAccess.file_exists(png_path), "修復で元の作品に画像を書き戻さない")
	DirAccess.rename_absolute(saved, png_path)


# 一時フォルダーに試験データを書き出す。
func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG " + label)
	return ok