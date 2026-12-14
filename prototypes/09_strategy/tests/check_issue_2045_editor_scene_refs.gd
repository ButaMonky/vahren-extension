# #2045：Root に帯を置かず、独立シーンだけが別イベントを使う作品を検査する。
# 合成作品と固有の保存先で、削除時の再確認、通常保存と修復用下書きを区別する。
extends SceneTree

# イベント画面からも使う演出編集部を先に読み、画面同士の読み込みの循環を避ける。
const CutEditor := preload("res://scripts/strategy/cutscene_editor.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


# 画面を表示せず、確認窓も試験の中で扱う。
func _initialize() -> void:
	root.gui_embed_subwindows = true
	_run.call_deferred()


# 作成した作品だけを対象に、実際の削除ボタンと文書の入出力を通す。
func _run() -> void:
	for nested: bool in [false, true]:
		await _check_delete(_project(nested), false)
		await _check_delete(_project(nested), true)
		_check_files(_project(nested))
	_check_controls()
	_check_paths()
	_check_same_name()
	_check_nested_list()
	for i in range(4):
		await process_frame
	print("独立シーンの参照保護　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 失敗した条件だけを記録する。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)


# ID で呼べる場面は各イベントの opening だけ。
func _event(id: String, shot: Dictionary) -> Dictionary:
	return {"id": id, "name": "合成" + id, "start": "opening", "nodes": [
		{"id": "opening", "kind": "shot", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end"}]}


# X への参照を独立面に直接、または独立面の埋め込み内に置く。
func _project(nested: bool) -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.intro_events = {}
	data.person_intro_events = {}
	var use := {"id": "link", "kind": "composition", "layer": 1, "start": 0.0, "end": 2.0,
		"shot_ref": {"event": "X", "node": "opening"}}
	var scene := {"scene_name": "独立B", "duration": 2.0, "tracks": [use]}
	if nested:
		scene.tracks = [{"id": "inside", "kind": "composition", "layer": 1, "start": 0.0,
			"end": 2.0, "shot": {"duration": 2.0, "tracks": [use]}}]
	var main := {"duration": 2.0, "tracks": [], "editor_scenes": [{"id": "b", "shot": scene}]}
	data.events = [_event("A", main), _event("X", {"duration": 2.0, "tracks": []})]
	return data


# 確認中に参照が増えた場合も、確定時には削除を拒否する。
func _check_delete(data: Dictionary, during: bool) -> void:
	var shot: Dictionary = data.events[0].nodes[0].shot
	var scenes: Array = shot.editor_scenes
	if during:
		shot.editor_scenes = []
	var board := EventEditor.new()
	board.scenario = data
	root.add_child(board)
	board.select_event(1)
	var before := data.duplicate(true)
	var button := board.find_child("StoryDeleteEvent", true, false) as Button
	await process_frame
	button.pressed.emit()
	var ask := board.find_child("ConfirmDeleteEvent", true, false) as ConfirmationDialog
	if during:
		_check(ask != null, "未使用時は確認する")
		shot.editor_scenes = scenes
		before = data.duplicate(true)
		if ask != null:
			ask.confirmed.emit()
	else:
		_check(ask == null, "参照中は確認前に拒否する")
	_check(board._status.text.contains("独立B") and board._status.text.contains("参照"), "参照元を表示")
	_check(data == before and not board.edit_state.is_dirty(), "イベントと帯を維持")
	board.free()
	await process_frame


# 正常時の保存、欠損時の書き込み拒否と修復のための往復を同じ作品で確認する。
func _check_files(data: Dictionary) -> void:
	var prefix := "user://refs2045_%d_%d_" % [OS.get_process_id(), Time.get_ticks_usec()]
	var path := prefix + "source.json"
	var copy := prefix + "copy.json"
	var draft := prefix + "draft.json"
	var doc := Document.new()
	doc.begin_trial_edit(data, {})
	var opened := Document.new()
	_check(doc.save(path) == OK and opened.open(path) == OK, "独立面の正常な保存と再読込")
	if opened.data.is_empty():
		return
	var digest := FileAccess.get_sha256(path)
	var scene: Dictionary = opened.data.events[0].nodes[0].shot.editor_scenes[0].shot
	_check(Composition.resolve(scene, opened.data).problem.is_empty(), "参照を解決")
	_check(Composition.choices(opened.data).size() == 2, "独立面は参照先の候補に足さない")
	opened.data.events.pop_back()
	_check(opened.save(path) == ERR_INVALID_DATA and opened.problem.contains("独立B")
		and FileAccess.get_sha256(path) == digest, "欠損時に正常な作品を上書きしない")
	_check(opened.save(copy) == ERR_INVALID_DATA and opened.problem.contains("X")
		and not FileAccess.file_exists(copy), "欠損時に別名ファイルを作らない")
	var repair := Document.new()
	_check(opened.save_draft(draft, path, digest, "参照の修復") == OK
		and repair.open_for_editing(draft) == OK and repair.data == opened.data, "修復用下書きを開ける")


# 削除するときに同時に消える参照は除外し、ほかのイベントと Root は従来どおり扱う。
func _check_controls() -> void:
	var data := _project(false)
	var shot: Dictionary = data.events[0].nodes[0].shot
	_check(Composition.event_referrer(data, "X").contains("独立B"), "独立面の使用元を検出")
	_check(Composition.referrer(data, "X", "opening").is_empty(), "場面単体の探索対象は変えない")
	shot.editor_scenes[0].shot.tracks[0].shot_ref.event = "A"
	_check(Composition.event_referrer(data, "A").is_empty(), "同時に消える参照だけなら削除可能")
	_check(Composition.event_referrer(data, "X").is_empty(), "無関係なイベントは削除可能")
	shot.tracks = shot.editor_scenes[0].shot.tracks.duplicate(true)
	shot.tracks[0].shot_ref.event = "X"
	_check(Composition.event_referrer(data, "X") == "合成A ／ opening", "Root の保護を維持")


# 同じ ID の帯に同じ欠損があっても Root の修復リンクは Root の行だけに付ける。
func _check_paths() -> void:
	var data := _project(false)
	data.events.pop_back()
	var shot: Dictionary = data.events[0].nodes[0].shot
	shot.tracks = shot.editor_scenes[0].shot.tracks.duplicate(true)
	var rows := Inspector.inspect(data).filter(func(row: Dictionary) -> bool:
		return String(row.get("message", "")).contains("X ／ opening"))
	_check(rows.size() == 2, "Root と独立面を別々に診断")
	var independent := false
	var ordinary := false
	for row: Dictionary in rows:
		if row.message.contains("独立B"):
			independent = not row.has("track_path") and row.message.contains("link")
		else:
			ordinary = row.get("track_path") == ["link"] and row.has("track_identity") \
				and row.track_identity.matches(shot.tracks[0])
	_check(independent, "Root へ誤誘導しない")
	_check(ordinary, "Root の修復先を維持")


# シーン名も帯IDも同じ兄弟は、一覧内で一意の面IDで区別する。
func _check_same_name() -> void:
	var data := _project(false)
	var scenes: Array = data.events[0].nodes[0].shot.editor_scenes
	scenes[0].id = "scene_first"
	scenes.append({"id": "scene_second", "shot": scenes[0].shot.duplicate(true)})
	scenes[0].shot.tracks = []
	_check(Composition.event_referrer(data, "X").contains("scene_second"), "使っている方の面IDを示す")
	scenes[0].shot = scenes[1].shot.duplicate(true)
	data.events.pop_back()
	var rows := Composition.issues(data)
	_check(rows.size() == 2 and rows[0].label.contains("scene_first")
		and rows[1].label.contains("scene_second"), "同名の二面の欠損を面IDで区別")


# 埋め込み内の一覧から独立面へ入るとき、一覧と帯の上限を別々に数える。
func _check_nested_list() -> void:
	var data := _project(true)
	var node: Dictionary = data.events[0].nodes[0]
	for i in range(4):
		node.shot = {"duration": 2.0, "tracks": [{"id": "wrap", "kind": "composition",
			"layer": 1, "start": 0.0, "end": 2.0, "shot": node.shot}]}
	_check(Document.validate(data).is_empty(), "埋め込み内にある独立面は正常")
	_check(Composition.event_referrer(data, "X").contains("独立B"), "深い独立面からの削除保護")
	data.events.pop_back()
	_check(Document.validate(data).contains("独立B"), "深い独立面の欠損も検出")
