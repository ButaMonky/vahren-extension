# 同じ九点・枠の試験を、中央を二本のボーンへ結んだ立ち絵で通す。
extends "res://tests/editor_cutscene_mesh_pins.gd"

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")


# 一本ずつの結果は異なるが、均等に結ぶと元の九点の試験と同じ軌跡を通る。
func _rig() -> Dictionary:
	var data := super._rig()
	data.parts[0].mesh[4].blend = {"bone":"reeled", "weight":0.5}
	data.bones.append({"id":"reeled", "parent":"root", "x":-1, "y":2})
	var tracks: Dictionary = data.clips.wave.tracks
	tracks.gust = {"x":[[0, 4, "in"], [1, 20]], "y":[[0, 6, "in"], [1, 4]]}
	tracks.reeled = {"x":[[0, -1, "in"], [1, 3]], "y":[[0, 2, "in"], [1, -12]]}
	return data


# 保存し直した二本の比率でどちらにも無い中央を作り、端の値も独立に確かめる。
func _model(data: Dictionary, rest: Dictionary) -> void:
	super._model(data, rest)
	var mesh: Array = data.parts[0].mesh
	_check(mesh[4].blend.bone == "reeled" and float(mesh[4].blend.weight) == 0.5,
		"読み直したデータが均等の重みを保つ")
	var altered := data.duplicate(true)
	altered.parts[0].mesh[4].blend.weight = 0.0
	var first := Rig.mesh_positions(Rig.sample(altered, "wave", 1.0).parts[0], SIZE)
	altered.parts[0].mesh[4].blend.weight = 1.0
	var second := Rig.mesh_positions(Rig.sample(altered, "wave", 1.0).parts[0], SIZE)
	_check(first[4].is_equal_approx(Vector2(36, 18)) and second[4].is_equal_approx(Vector2(24, 6)),
		"それぞれの骨の中央は混ぜた後の位置とは異なる")


# 下見と実際の戦闘に加え、保存した戦略作品の本番イベントからも同じ絵を描く。
func _render(folder: String, path: String) -> void:
	await super._render(folder, path)
	var event_shot := {"duration":1.5, "tracks":[
		{"id":"back", "kind":"background", "source":folder.path_join("back.png"), "start":0.0, "end":1.5},
		{"id":"portrait", "kind":"portrait", "source":path, "start":0.0, "end":1.5,
			"properties":{"x":ANCHOR.x, "y":ANCHOR.y, "scale":SCALE, "clip":"wave"}, "keys":{}},
	]}
	var author := Author.new()
	author.data = Loader.load_json("res://data/strategy/city_workshop.json")
	author.data.events[0].nodes[0].shot = event_shot
	var story := folder.path_join("story.json")
	if not _check(author.save(story) == OK and author.open(story) == OK, "重みのある立ち絵を使った戦略作品を保存して開く"):
		return
	var game := Player.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _check(game.begin(author.data.events[0], {}), "保存した戦略イベントをゲームで開始する"):
		game.set_process(false)
		game._canvas.seek(1.0)
		_check(_near(await _read(game._canvas, Vector2(30, 12)), MARK),
			"戦略イベントでも重みで混ぜた中央の絵を同じ画素に描く")
	game.free()
	await process_frame
