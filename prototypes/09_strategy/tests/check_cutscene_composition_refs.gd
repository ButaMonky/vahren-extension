# 別の場面を参照する演出を、その時点で保存された場面から組み立てる。
extends SceneTree

const Compositions := preload("res://scripts/strategy/cutscene_composition.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")

var success := 0
var failed := 0


func _initialize() -> void:
	var child := {"duration": 3.0, "tracks": [{"id": "b", "kind": "background", "source": "set.png",
		"start": 0.0, "end": 3.0}]}
	var parent := {"duration": 4.0, "tracks": [_ref("one", "e2", "child"), _ref("two", "e2", "child")]}
	var project := {"events": [
		{"id": "e1", "name": "導入", "nodes": [_node("main", parent)]},
		{"id": "e2", "name": "広場", "nodes": [_node("child", child)]},
	]}
	var origin := {"event": "e1", "node": "main"}
	var resolved := Compositions.resolve(parent, project, origin)
	_check(resolved.problem.is_empty() and resolved.shot.tracks.size() == 2
		and resolved.shot.tracks[0].shot.tracks[0].source == "set.png", "別のイベントと同じ参照の再利用")
	_check(not resolved.shot.tracks[0].has("shot_ref") and parent.tracks[0].has("shot_ref"),
		"素材を展開しても作者の参照を書き換えない")
	_check(Compositions.referrer(project, "e2", "child") == "導入 ／ main", "使っている場面の名前を出す")
	_check(Compositions.choices(project).size() == 2 and Compositions.choices(project)[1].duration == 3.0,
		"演出の一覧に題名と長さを出す")
	var paths := PackedStringArray()
	BattleCutscene.change_sources(resolved.shot, func(path: String, _kind: String) -> String:
		paths.append(path)
		return "test/" + path)
	_check(paths == PackedStringArray(["set.png", "set.png"]) and child.tracks[0].source == "set.png",
		"埋め込んだすべての演出の素材を探し、参照元に書き戻さない")
	child.tracks[0].source = "edited.png"
	var after: Dictionary = Compositions.resolve(parent, project, origin).shot
	_check(after.tracks[1].shot.tracks[0].source == "edited.png", "参照元の変更を再解決で拾う")
	child.tracks.append(_ref("back", "e1", "main"))
	_check(Compositions.resolve(parent, project, origin).problem.contains("循環"), "イベントをまたぐ循環を止める")
	_check(Compositions.issues(project).size() == 2, "循環のある両方の場面を検査で示す")
	child.tracks.pop_back()
	parent.tracks[1].shot_ref.node = "missing"
	_check(Compositions.resolve(parent, project, origin).problem.contains("missing"),
		"見つからない参照を場面IDで知らせる")
	parent.tracks.pop_back()
	parent.tracks[0].shot_ref = origin
	_check(Compositions.resolve(parent, project, origin).problem.contains("循環"), "直接の自己参照も止める")
	var map := {"gimmick_scripts": {"one": {"tracks": [{"type": "cutscene", "shot": parent}]}}}
	_check(BattleCutscene.resolve_map(map, "user://map.json").problem.contains("戦闘の演出の参照"),
		"戦闘の台本に展開されていない参照があれば、作品に同梱する前に知らせる")
	print("演出の参照と持ち運び　成功 %d、失敗 %d" % [success, failed])
	quit(int(failed != 0))


func _ref(id: String, event: String, node: String) -> Dictionary:
	return {"id": id, "kind": "composition", "start": 0.0, "end": 2.0, "shot_ref": {"event": event, "node": node}}


func _node(id: String, shot: Dictionary) -> Dictionary:
	return {"id": id, "title": id, "kind": "shot", "shot": shot}


func _check(ok: bool, label: String) -> void:
	if ok:
		success += 1
	else:
		failed += 1
		print("NG: " + label)
