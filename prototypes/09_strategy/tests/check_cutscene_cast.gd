# #1185：出演者の差し替えの計算、展開、検査、作品の書き出し。
extends SceneTree

const Cast := preload("res://scripts/strategy/cutscene_cast.gd")
const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const OLD := "res://library/共通/motions/workshop_spearman/motion.json"
const OTHER := "res://library/共通/motions/temae_yarare_sample/motion.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func portrait(id: String, source: String, start := 0.0, end := 4.0) -> Dictionary:
	return {"id": id, "kind": "portrait", "start": start, "end": end, "source": source,
		"properties": {"x": 640.0, "y": 500.0, "scale": 3.0}}


func child() -> Dictionary:
	var first := portrait("p1", OLD, 0.0, 2.0)
	first.split_group = "p1"
	first.properties.clip = "お辞儀"
	first.keys = {"expression": [[0.5, "笑顔"]], "mouth": [[0.5, "あ"]]}
	var second := portrait("p2", OLD, 2.0, 4.0)
	second.split_group = "p1"
	second.keys = {"clip": [[0.0, "手を振る"]]}
	var other := portrait("p3", OTHER)
	other.properties.clip = "別の人の動き"
	var text := {"id": "t1", "kind": "text", "start": 0.0, "end": 4.0, "speaker": "灯", "properties": {"text": "や"},
		"expressions": {"p1": "怒り"}, "line_motion": {"portrait": "p1", "clip": "うなずく"}}
	return {"duration": 4.0, "tracks": [first, second, other, text]}


func band(id: String, cast := {}) -> Dictionary:
	var result := {"id": id, "kind": "composition", "start": 0.0, "end": 4.0,
		"shot_ref": {"event": "talk", "node": "s1"}}
	if not cast.is_empty():
		result.cast = cast
	return result


func project(parent: Dictionary) -> Dictionary:
	return {"events": [{"id": "talk", "nodes": [{"id": "s1", "kind": "shot", "shot": child()}]},
		{"id": "main", "nodes": [{"id": "m1", "kind": "shot", "shot": parent}]}]}


func sources(shot: Dictionary) -> Array:
	return shot.tracks.filter(func(t: Dictionary) -> bool: return t.kind == "portrait").map(
		func(t: Dictionary) -> String: return t.source)


func run() -> void:
	var cast := {"from": "p2", "source": OTHER}
	var parent := {"duration": 4.0, "tracks": [band("a", cast), band("b")]}
	check(Cuts.validate(parent).is_empty(), "差し替えのある帯が通る：" + Cuts.validate(parent))
	var work := project(parent)
	var before := work.duplicate(true)
	var origin := {"event": "main", "node": "m1"}
	var result := Composition.resolve(parent, work, origin)
	check(result.problem.is_empty(), "展開できる：" + result.problem)
	var a: Dictionary = result.shot.tracks[0]
	var b: Dictionary = result.shot.tracks[1]
	check(sources(a.shot) == [OTHER, OTHER, OTHER], "分割した話し手の全部の帯が変わる")
	check(sources(b.shot) == [OLD, OLD, OTHER], "もう片方は変わらない")
	check(not a.has("cast") and not a.has("shot_ref"), "展開した結果に cast を残さない")
	check(work == before, "元の場面と帯を書き換えない")
	var plain := {"duration": 4.0, "tracks": [band("a"), band("b")]}
	check(Composition.resolve(plain, project(plain), origin).shot.tracks[1] == b, "cast 無しは変更前と同じ結果")

	var lost := {"duration": 4.0, "tracks": [band("a", {"from": "無い", "source": OTHER})]}
	result = Composition.resolve(lost, project(lost), origin)
	check(result.problem.is_empty() and sources(result.shot.tracks[0].shot) == [OLD, OLD, OTHER], "無い from は元の出演者のまま進む")

	# 差し替えは直下の子だけ。
	var middle := {"duration": 4.0, "tracks": [portrait("p1", OLD), band("inner")]}
	var deep := {"duration": 4.0, "tracks": [{"id": "outer", "kind": "composition", "start": 0.0, "end": 4.0,
		"shot_ref": {"event": "mid", "node": "n"}, "cast": {"from": "p1", "source": OTHER}}]}
	var nested := project(deep)
	nested.events.append({"id": "mid", "nodes": [{"id": "n", "kind": "shot", "shot": middle}]})
	var got: Dictionary = Composition.resolve(deep, nested, origin).shot.tracks[0].shot
	check(got.tracks[0].source == OTHER and got.tracks[1].shot.tracks[0].source == OLD, "孫の場面には効かない")

	var rig: Dictionary = Rig.load_file(OTHER)
	var names := Cast.missing(child().tracks, cast, rig)
	for wanted: String in ["動き「お辞儀」がありません", "動き「手を振る」がありません", "動き「うなずく」がありません",
			"表情「笑顔」がありません", "表情「怒り」がありません", "口「あ」がありません"]:
		check(wanted in names, wanted)
	check(names.size() == 6, "別の人の名前は数えない：" + str(names))
	check(Cast.missing(child().tracks, {"from": "無い", "source": OTHER}, rig).is_empty(), "無い from は一覧が空")

	var embedded := {"duration": 4.0, "tracks": [{"id": "e", "kind": "composition", "start": 0.0, "end": 4.0,
		"shot": {"duration": 4.0, "tracks": []}, "cast": cast}]}
	check(Cuts.validate(embedded).contains("参照する帯"), "shot_ref の無い帯の cast は理由が出る")
	for bad: Variant in ["x", {"from": "p1"}, {"from": 1, "source": OTHER}]:
		var wrong := {"duration": 4.0, "tracks": [band("a")]}
		wrong.tracks[0].cast = bad
		check(Cuts.validate(wrong).contains("差し替え"), "型違いは理由が出る：" + str(bad))
	export_work()
	finish()


# 外の絵に差し替えた作品を書き出し、元を消して別の場所で開く。
func export_work() -> void:
	var base := "user://check_cutscene_cast_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(base)
	var picture := ProjectSettings.globalize_path(base.path_join("person.png"))
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color.GREEN)
	image.save_png(picture)
	var data := project({"duration": 4.0, "tracks": [band("a", {"from": "p1", "source": picture})]})
	var used: Array = Assets._references(data).filter(func(ref: Dictionary) -> bool: return ref.get("field") == "cast")
	check(used.size() == 1 and used[0].path == picture and Assets.supports_cutscene_images(used[0]), "素材の一覧に差し替えが入る")
	var assets := Assets.new()
	var folder := base.path_join("work")
	var error: int = assets.export_folder(folder, data, func(path: String, payload: Dictionary) -> Error:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(payload))
		return OK)
	check(error == OK, "書き出せる：" + assets.problem)
	DirAccess.remove_absolute(picture)
	var moved := base.path_join("moved")
	DirAccess.rename_absolute(folder, moved)
	var loaded: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(moved.path_join(Assets.FILE_NAME)))
	check(String(loaded.events[1].nodes[0].shot.tracks[0].cast.source).begins_with("./assets/"), "作品の中の素材を指す")
	var opener := Assets.new()
	opener.resolve(loaded, moved)
	var path: String = loaded.events[1].nodes[0].shot.tracks[0].cast.source
	check(opener.problem.is_empty() and FileAccess.file_exists(path), "別の場所で開いても素材がある：" + opener.problem)


func check(value: bool, message: String) -> void:
	if value:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: " + message)


func finish() -> void:
	print("check_cutscene_cast: passed=%d failed=%d" % [passed, failed])
	quit(1 if failed else 0)
