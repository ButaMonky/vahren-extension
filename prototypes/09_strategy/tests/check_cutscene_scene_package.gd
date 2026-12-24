# #1187 演出をまとめて書き出し・取り込み（計算と書き込み）。
extends SceneTree

const Package := preload("res://scripts/strategy/cutscene_scene_package.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const BASE := "user://issue1187_check"
var failed := 0
var passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


static func _png(path: String, color: Color) -> String:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.save_png(path)
	return path


static func _wipe(path: String) -> void:
	Package._remove_tree(path)


func _image(id: String, kind: String, source: String) -> Dictionary:
	return {"id": id, "kind": kind, "start": 0.0, "end": 4.0, "source": source}


func _band(id: String, node: String) -> Dictionary:
	return {"id": id, "kind": "composition", "start": 0.0, "end": 4.0, "source_in": 0.0,
		"shot_ref": {"event": "main", "node": node}}


func _node(id: String, title: String, tracks: Array) -> Dictionary:
	return {"id": id, "kind": "shot", "title": title, "shot": {"duration": 4.0, "tracks": tracks}, "next": "end"}


func _project() -> Dictionary:
	var green := _png(BASE + "/src/a/same.png", Color.GREEN)
	var blue := _png(BASE + "/src/b/same.png", Color.BLUE)
	var red := _png(BASE + "/src/c/red.png", Color.RED)
	var other := _png(BASE + "/src/d/other.png", Color.YELLOW)
	var first := _band("first", "child")
	first.cast = {"from": "p", "source": other}
	var parent := _node("parent", "橋の場面", [_image("bg", "background", green), first, _band("second", "child")])
	parent.shot.editor_scenes = [{"tracks": [_image("x", "background", red)]}]
	return {"events": [{"id": "main", "name": "本編", "start": "parent", "trigger_lua": "return true", "nodes": [parent,
		_node("child", "灯火", [_image("bg", "background", blue), _band("g", "grand")]),
		_node("grand", "星", [_image("bg", "background", green)]),
		_node("unrelated", "無関係", [_image("bg", "background", red)]),
		{"id": "end", "kind": "end", "text": ""}]}]}


func _colors(shot: Dictionary) -> Color:
	return Image.load_from_file(shot.tracks[0].source).get_pixel(0, 0)


func _listing(path: String) -> Array:
	var out: Array = []
	for leaf: String in DirAccess.get_files_at(path):
		out.append(path.path_join(leaf))
	for leaf: String in DirAccess.get_directories_at(path):
		out.append(path.path_join(leaf) + "/")
		out.append_array(_listing(path.path_join(leaf)))
	return out


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _run() -> void:
	_wipe(BASE)
	DirAccess.make_dir_recursive_absolute(BASE)
	var project := _project()
	var before := project.duplicate(true)
	var origin := {"event": "main", "node": "parent"}
	var collected := Package.collect(project, origin)
	_check(collected.problem == "", "集める " + collected.problem)
	_check(collected.scenes == ["橋の場面", "灯火", "星"], "場面は親子孫の3つ %s" % [collected.scenes])
	_check(collected.assets.size() == 3, "素材は緑・青・差し替えの3つ %s" % [collected.assets])
	var folder := BASE + "/橋の場面"
	var written := Package.write(folder, collected)
	_check(written == "", "書き出し " + written)
	_check(project == before, "書き出しで作品が変わらない")
	_check(DirAccess.get_files_at(folder + "/assets").size() == 3, "assets は3つ")
	_check(not DirAccess.dir_exists_absolute(folder + "/scripts"), "Lua は持ち出さない")
	var text := FileAccess.get_file_as_string(folder + "/シナリオ.json")
	_check(not "user://" in text and not "trigger_lua" in text and not "unrelated" in text and not "editor_scenes" in text, "余分な物が無い")
	_check(Package.write(folder, collected) != "", "同じ名前には上書きしない")
	_check(DirAccess.get_directories_at(BASE).size() == 2, "作業用のフォルダーが残らない %s" % [DirAccess.get_directories_at(BASE)])

	_wipe(BASE + "/src")
	var target := {"events": [{"id": "main", "name": "別の作品", "start": "parent", "nodes": [
		_node("parent", "そのまま", []), {"id": "end", "kind": "end", "text": ""}]}]}
	var kept: Dictionary = target.events[0].duplicate(true)
	var made: Array[String] = []
	for round_number in 2:
		var loaded := Package.read(folder)
		_check(loaded.problem == "", "読む " + loaded.problem)
		var merged := Package.merge(target, loaded.payload)
		_check(merged.problem == "", "足す " + merged.problem)
		if merged.problem != "":
			break
		made.append(merged.event.id)
	_check(made.size() == 2 and made[0] != made[1] and target.events.size() == 3, "2回取り込むと別の2つ")
	_check(target.events[0] == kept, "元の場面は変わらない")
	if made.size() == 2:
		var event: Dictionary = target.events[1]
		_check(not event.has("trigger_lua"), "きっかけは付けない")
		_check(_colors(event.nodes[0].shot) == Color.GREEN and _colors(event.nodes[1].shot) == Color.BLUE, "元を消しても絵が出る")
		var first: Dictionary = event.nodes[0].shot.tracks[1]
		_check(first.shot_ref.event == made[0] and first.shot_ref.node == event.nodes[0].shot.tracks[2].shot_ref.node, "同じ子は1つ")
		_check(Image.load_from_file(first.cast.source).get_pixel(0, 0) == Color.YELLOW, "差し替えの素材")
		# 保存して読み直し、本番の読み込みで再生できる。
		_write_text(BASE + "/saved.json", JSON.stringify(target, "\t", false, true))
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BASE + "/saved.json"))
		var again: Dictionary = saved.events[1]
		_check(Flow.validate(again) == "", "再読込の検査 " + Flow.validate(again))
		var resolved := Composition.resolve(again.nodes[0].shot, saved, {"event": again.id, "node": again.nodes[0].id})
		_check(resolved.problem == "", "再生の展開 " + resolved.problem)
		var player := Flow.new()
		_check(player.start(again) and player.current().kind == "shot", "本番で始まる")

	var stores := DirAccess.get_directories_at("user://cutscene_packs")
	var snapshot := target.duplicate(true)
	# 輪・無い子・無い素材は書き出さない。
	for case: String in ["cycle", "child", "asset", "model"]:
		var broken := _project()
		var nodes: Array = broken.events[0].nodes
		if case == "cycle":
			nodes[2].shot.tracks.append(_band("back", "parent"))
		elif case == "child":
			nodes[2].shot.tracks.append(_band("lost", "nowhere"))
		elif case == "asset":
			nodes[2].shot.tracks[0].source = BASE + "/src/none.png"
		else:
			nodes[2].shot.tracks[0]["model_object"] = {"file": OS.get_user_data_dir() + "/hero.glb"}
		var got := Package.collect(broken, origin)
		_check(got.problem != "", "中止する " + case)
		_check(Package.write(BASE + "/bad_" + case, got) != "" and not DirAccess.dir_exists_absolute(BASE + "/bad_" + case), "残らない " + case)

	var good := FileAccess.get_file_as_string(folder + "/シナリオ.json")
	var outside := _png(BASE + "/outside.png", Color.RED)
	var cases := {"壊れたJSON": good.left(40), "上へ出る": good.replace("./assets/0001.png", "./assets/../../outside.png"),
		"絶対パス": good.replace("./assets/0001.png", ProjectSettings.globalize_path(outside)),
		"user": good.replace("./assets/0001.png", outside), "res上": good.replace("./assets/0001.png", "res://../x.png"),
		"無い素材": good.replace("./assets/0001.png", "./assets/9999.png"),
		"Lua場面": good.replace("\"kind\": \"end\"", "\"kind\": \"lua_effect\""),
		"版が文字": good.replace("\"cutscene_pack\": 1", "\"cutscene_pack\": \"1\""),
		"版が真偽": good.replace("\"cutscene_pack\": 1", "\"cutscene_pack\": true"),
		"種類が数": good.replace("\"kind\": \"end\"", "\"kind\": 1"),
		"帯の種類が数": good.replace("\"kind\": \"background\"", "\"kind\": 1"),
		"順番が数": good.replace("\"duration\":", "\"layer_order\": 1, \"duration\":"),
		"知らない帯と型違い": good.replace("\"duration\":", "\"layer_order\": 1, \"duration\":").replace("\"background\"", "\"zzz\"")}
	for case: String in cases:
		var bad := BASE + "/in_" + case
		DirAccess.make_dir_recursive_absolute(bad + "/assets")
		for leaf: String in DirAccess.get_files_at(folder + "/assets"):
			DirAccess.copy_absolute(folder + "/assets/" + leaf, bad + "/assets/" + leaf)
		_check(cases[case] != good, "試験の置き換え " + case)
		_write_text(bad + "/シナリオ.json", cases[case])
		var files := _listing(bad)
		var loaded := Package.read(bad)
		_check(loaded.problem != "", "受け付けない " + case)
		_check(_listing(bad) == files, "読むだけ " + case)
	_check(target == snapshot and DirAccess.get_directories_at("user://cutscene_packs") == stores, "失敗で作品と置き場が変わらない")
	# 読んだ後に素材が消えた場合も残り物が無い。
	var later := Package.read(folder)
	DirAccess.remove_absolute(folder + "/assets/0002.png")
	_check(Package.merge(target, later.payload).problem != "", "足すときに中止")
	_check(target == snapshot and DirAccess.get_directories_at("user://cutscene_packs") == stores, "中止で残り物が無い")

	for id: String in made:
		_wipe("user://cutscene_packs/" + id)
	_wipe(BASE)
	print("成功 %d / 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
