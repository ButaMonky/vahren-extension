# 演出（親の場面と、使っている子・孫と素材）を1つのフォルダーにまとめて、別の作品へ移す（#1187）。
# 取り込むフォルダーは信頼しない。知っている項目だけを作り直し、フォルダーの外を指すパスは受け付けない。
extends RefCounted

const Assets := preload("scenario_assets.gd")
const Flow := preload("scenario_event.gd")
const Cuts := preload("cutscene_sample.gd")
const Composition := preload("cutscene_composition.gd")
const AppMenu := preload("cutscene_app_menu.gd")
const EXPORT := "演出をまとめて書き出す…"
const IMPORT := "まとめた演出を取り込む…"
const COMMANDS: Array[String] = [EXPORT, IMPORT]
const PACK_ID := "pack"
const STORE := "user://cutscene_packs"
const JSON_LIMIT := 32 * 1024 * 1024


# 検査の途中で起きたスクリプトエラーを数える。
class Trap extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			count += 1


# 文章と区別して、ファイルの場所だと判断する拡張子。
const FILE_EXTENSIONS: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp", "svg", "gif", "wav", "ogg", "mp3", "flac",
	"aac", "m4a", "opus", "ogv", "mp4", "webm", "avi", "mov", "ttf", "otf", "woff", "woff2", "json", "glb", "gltf",
	"fbx", "obj", "pmx", "pmd", "vmd", "vrm", "bvh", "lua", "txt", "res", "tres", "tscn", "gd", "gdshader"]


# 書き出す場面と素材を集める。何も書かない。
static func collect(project: Dictionary, origin: Dictionary) -> Dictionary:
	var result := {"payload": {}, "scenes": [], "assets": [], "problem": ""}
	var scenes := _scenes(project)
	var key := [origin.get("event", ""), origin.get("node", "")]
	if not scenes.has(key):
		result.problem = "この演出は作品のイベントに入っていないため、まとめられません。"
		return result
	var ids := {}
	var order: Array = []
	result.problem = _gather(key, scenes, ids, order, [])
	if not result.problem.is_empty():
		return result
	var nodes: Array = []
	for index: int in order.size():
		var source: Dictionary = scenes[order[index]]
		var shot: Dictionary = (source.shot as Dictionary).duplicate(true)
		shot.erase("editor_scenes")
		_relink(shot, ids, 0)
		var title := String(source.get("title", source.get("id", "")))
		nodes.append({"id": ids[order[index]], "kind": "shot", "title": title, "shot": shot,
			"next": "s%d" % (index + 2) if index + 1 < order.size() else "end"})
		result.scenes.append(title)
	nodes.append({"id": "end", "kind": "end", "text": ""})
	var payload := {"cutscene_pack": 1, "events": [
		{"id": PACK_ID, "name": String(result.scenes[0]), "start": "s1", "nodes": nodes}]}
	var data := {"events": payload.events}
	var missing := Assets.missing_uses(data, "")
	if not missing.is_empty():
		var lines := PackedStringArray()
		for row: Dictionary in missing:
			lines.append(String(row.message))
		result.problem = "見つからないか開けない素材があるため、書き出せません。\n" + "\n".join(lines)
		return result
	for ref: Dictionary in Assets._references(data):
		if not result.assets.has(ref.path):
			result.assets.append(ref.path)
	var leftover := _unknown_path(data, false)
	if not leftover.is_empty():
		result.problem = "まとめて持ち出せない素材（モデルファイルなど）があるため、書き出せません。\n" + leftover
		return result
	result.payload = payload
	return result


# 新しいフォルダーにだけ書く。別の名前の作業用フォルダーで作り、全部できてから名前を付ける。
static func write(folder: String, collected: Dictionary) -> String:
	if not String(collected.get("problem", "")).is_empty():
		return collected.problem
	if collected.get("payload", {}).is_empty():
		return "書き出す演出がありません。"
	if DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(folder):
		return "同じ名前のフォルダーかファイルがあるため、書き出せません。別の名前にしてください。"
	var working := "%s.tmp-%s" % [folder, _random()]
	var assets := Assets.new()
	var writer := func(path: String, packed: Dictionary) -> Error:
		var document := {"cutscene_pack": 1, "events": packed.events}
		if not _unknown_path({"events": packed.events}, true).is_empty():
			return ERR_INVALID_DATA
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return FileAccess.get_open_error()
		file.store_string(JSON.stringify(document, "\t", false, true))
		file.flush()
		return file.get_error()
	var error := assets.export_folder(working, collected.payload, writer, "", false)
	if error == OK:
		error = DirAccess.rename_absolute(working, folder)
	if error != OK:
		_remove_tree(working)
		return assets.problem if not assets.problem.is_empty() else "演出を書き出せませんでした。"
	return ""


# フォルダーを読み、形と素材の場所を検査する。何も書かない。
static func read(folder: String) -> Dictionary:
	var path := folder.path_join(Assets.FILE_NAME)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _refuse("このフォルダーに「%s」がありません。まとめて書き出したフォルダーを選んでください。" % Assets.FILE_NAME)
	if file.get_length() > JSON_LIMIT:
		return _refuse("「%s」が大きすぎます。" % Assets.FILE_NAME)
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return _refuse("「%s」が壊れています（%d行）。" % [Assets.FILE_NAME, json.get_error_line() + 1])
	var data: Variant = json.data
	var version: Variant = data.get("cutscene_pack") if data is Dictionary else null
	if not (version is float or version is int) or version != 1 or not data.get("events") is Array \
			or data.events.size() != 1 or not data.events[0] is Dictionary:
		return _refuse("まとめた演出の形式ではありません。")
	var source: Dictionary = data.events[0]
	if not source.get("name") is String or not source.get("start") is String or not source.get("nodes") is Array:
		return _refuse("まとめた演出の場面を読めません。")
	# 知っている項目だけを作り直す。きっかけの条件や Lua の場面は持ち込まない。
	var nodes: Array = []
	for node: Variant in source.nodes:
		if not node is Dictionary or not node.get("id") is String:
			return _refuse("まとめた演出の場面を読めません。")
		if not node.get("kind") is String:
			return _refuse("まとめた演出の場面を読めません。")
		if node.get("kind") == "shot" and node.get("shot") is Dictionary and node.get("next") is String:
			var shot: Dictionary = node.shot
			shot.erase("editor_scenes")
			nodes.append({"id": node.id, "kind": "shot", "title": str(node.get("title", node.id)), "shot": shot, "next": node.next})
		elif node.get("kind") == "end":
			nodes.append({"id": node.id, "kind": "end", "text": str(node.get("text", ""))})
		else:
			return _refuse("まとめた演出に入れられない種類の場面があります。")
	var event := {"id": PACK_ID, "name": source.name, "start": source.start, "nodes": nodes}
	# 型のおかしい値で検査が途中で打ち切られると「問題なし」に見えるので、打ち切りを数えて断る。
	var trap := Trap.new()
	OS.add_logger(trap)
	var problem := _inspect(folder, event)
	OS.remove_logger(trap)
	if trap.count > 0:
		return _refuse("まとめた演出の中身の形が正しくないため、取り込めません。")
	if not problem.is_empty():
		return _refuse(problem)
	return {"payload": {"cutscene_pack": 1, "events": [event], "folder": folder}, "problem": ""}


static func _inspect(folder: String, event: Dictionary) -> String:
	var problem := Flow.validate(event)
	if not problem.is_empty():
		return problem
	_shorten_video_names(event)
	var trial := {"events": [event]}
	var broken := Composition.issues(trial)
	if not broken.is_empty():
		return String(broken[0].problem)
	return _asset_problem(folder, trial)


# read の結果を作品へ足す。素材は新しい置き場へ写し、失敗したら作品も置き場も元のままにする。
static func merge(project: Dictionary, payload: Dictionary) -> Dictionary:
	if project.has("events") and not project.events is Array:
		return {"event": {}, "problem": "作品のイベントの一覧が壊れています。"}
	var folder: String = payload.get("folder", "")
	var event: Dictionary = (payload.events[0] as Dictionary).duplicate(true)
	# 読んだ後でフォルダーが変わっていても、ここで改めて確かめる。
	var problem := _asset_problem(folder, {"events": [event]})
	if not problem.is_empty():
		return {"event": {}, "problem": problem}
	var id := "pack_" + _random()
	while _has_event(project, id) or DirAccess.dir_exists_absolute(STORE.path_join(id)):
		id = "pack_" + _random()
	var store := STORE.path_join(id)
	var target := store.path_join("assets")
	if DirAccess.make_dir_recursive_absolute(target) != OK:
		return {"event": {}, "problem": "素材の置き場を作れません。"}
	event.id = id
	for node: Dictionary in event.nodes:
		if node.kind == "shot":
			_retarget(node.shot, id, 0)
	var data := {"events": [event]}
	var copied := {}
	for ref: Dictionary in Assets._references(data):
		var path: String = ref.path
		if not path.begins_with(Assets.PREFIX):
			continue
		var leaf := path.trim_prefix(Assets.PREFIX)
		var leaves: Array = [leaf]
		if String(ref.get("pack_kind", ref.kind)) == "rig":
			leaves.append_array(_rig_leaves(folder.path_join("assets").path_join(leaf)))
		for name: String in leaves:
			if problem.is_empty() and not copied.has(name):
				copied[name] = true
				if DirAccess.copy_absolute(folder.path_join("assets").path_join(name), target.path_join(name)) != OK:
					problem = "素材を写せませんでした：" + name
		ref.owner[ref.key] = target.path_join(leaf)
	if problem.is_empty():
		problem = Flow.validate(event)
	if problem.is_empty():
		var missing := Assets.missing_uses(data, "")
		if not missing.is_empty():
			problem = "開けない素材があります。\n" + String(missing[0].message)
	if not problem.is_empty():
		_remove_tree(store)
		return {"event": {}, "problem": problem}
	if not project.has("events"):
		project.events = []
	project.events.append(event)
	return {"event": event, "problem": ""}


# merge で足した物を取り消す。
static func discard(project: Dictionary, event: Dictionary) -> void:
	for index: int in range(project.get("events", []).size() - 1, -1, -1):
		if is_same(project.events[index], event):
			project.events.remove_at(index)
	_remove_tree(STORE.path_join(String(event.id)))


# 取り込んで、開いている場面の再生位置にシーンの帯を1つ置く。空なら成功。
static func import_into(board: Control, folder: String) -> String:
	if board.shot.is_empty() or board._origin.is_empty():
		return "取り込み先の演出がありません。作品のイベントの演出を開いてから選んでください。"
	var loaded := read(folder)
	if not loaded.problem.is_empty():
		return loaded.problem
	var merged := merge(board._project, loaded.payload)
	if not merged.problem.is_empty():
		return merged.problem
	var event: Dictionary = merged.event
	var reference := {"event": event.id, "node": event.start}
	var problem: String = board._check_composition(reference)
	var count: int = board.shot.tracks.size()
	if problem.is_empty():
		var choices: Array = board._composition_choices.duplicate()
		var labels: Dictionary = board._composition_labels.duplicate()
		var length := 0.0
		board._composition_choices = Composition.choices(board._project, board._origin)
		for candidate: Dictionary in board._composition_choices:
			board._composition_labels[[candidate.event, candidate.node]] = candidate.label
			if candidate.event == event.id and candidate.node == event.start:
				length = float(candidate.duration)
		if length > 0.0:
			board._set_composition(reference, length, {})
		if board.shot.tracks.size() == count:
			problem = "今の再生位置にシーンの帯を置けませんでした。空いたレイヤーや鍵を確かめてください。"
			board._composition_choices = choices
			board._composition_labels = labels
	if not problem.is_empty():
		discard(board._project, event)
		return problem
	_mark_unsaved(board)
	return ""


# 上のメニューから呼ぶ。できないときは理由を出す。
static func open(board: Control, label: String) -> void:
	if board.shot.is_empty() or board._origin.is_empty():
		AppMenu.show_info(board, label, "作品のイベントの演出を開いてから選んでください。")
		return
	board._finish_current_gesture()
	board.pause()
	if label == IMPORT:
		var chooser := _chooser(board, "StoryScenePackageImport", "まとめた演出のフォルダーを選ぶ", FileDialog.FILE_MODE_OPEN_DIR)
		chooser.dir_selected.connect(_finish_import.bind(board, chooser))
		chooser.popup_centered(Vector2i(900, 600))
		return
	var collected := collect(board._project, board._origin)
	if not collected.problem.is_empty():
		AppMenu.show_info(board, label, collected.problem)
		return
	var confirm := ConfirmationDialog.new()
	confirm.name = "StoryScenePackageList"
	confirm.title = label
	confirm.ok_button_text = "保存先を選ぶ"
	confirm.cancel_button_text = "取り消し"
	var list := TextEdit.new()
	list.name = "StoryScenePackageContents"
	list.editable = false
	list.custom_minimum_size = Vector2(640, 360)
	list.text = "入れる場面（%d）\n%s\n\n入れる素材（%d）\n%s\n\n帯の中に書いたスクリプトは、そのまま入ります。scripts フォルダーの Lua ファイルは入りません。" % [
		collected.scenes.size(), "\n".join(PackedStringArray(collected.scenes)),
		collected.assets.size(), "\n".join(PackedStringArray(collected.assets))]
	confirm.add_child(list)
	confirm.confirmed.connect(_choose_target.bind(board, collected, confirm))
	confirm.canceled.connect(confirm.queue_free)
	board.add_child(confirm)
	confirm.popup_centered()


static func _chooser(board: Control, node_name: String, title: String, mode: FileDialog.FileMode) -> FileDialog:
	var chooser := FileDialog.new()
	chooser.name = node_name
	chooser.title = title
	chooser.file_mode = mode
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.canceled.connect(chooser.queue_free)
	board.add_child(chooser)
	return chooser


static func _choose_target(board: Control, collected: Dictionary, confirm: ConfirmationDialog) -> void:
	confirm.queue_free()
	var chooser := _chooser(board, "StoryScenePackageExport", "新しいフォルダーの名前と場所", FileDialog.FILE_MODE_SAVE_FILE)
	chooser.current_file = String(collected.scenes[0]).validate_filename()
	chooser.file_selected.connect(_finish_export.bind(board, collected, chooser))
	chooser.popup_centered(Vector2i(900, 600))


static func _finish_export(path: String, board: Control, collected: Dictionary, chooser: FileDialog) -> void:
	chooser.queue_free()
	var problem := write(path, collected)
	AppMenu.show_info(board, EXPORT, "書き出しました。\n" + path if problem.is_empty() else problem)


static func _finish_import(folder: String, board: Control, chooser: FileDialog) -> void:
	chooser.queue_free()
	var problem := import_into(board, folder)
	AppMenu.show_info(board, IMPORT, problem if not problem.is_empty() else
		"取り込んで、今の再生位置にシーンの帯を置きました。\n「元に戻す」で帯は消えますが、足したイベントは作品に残ります。\nイベントの一覧には、イベントを選び直すと表示されます。\n帯の中にスクリプトがあると下見で動きます。信頼できる相手の演出だけを取り込んでください。")


# 演出の履歴を戻しても足したイベントは残るので、イベントエディターに未保存として覚えさせる。
static func _mark_unsaved(board: Control) -> void:
	var node: Node = board.get_parent()
	while node != null:
		if "edit_state" in node and node.has_method("_changed"):
			node.call("_changed")
			return
		node = node.get_parent()


static func _scenes(project: Dictionary) -> Dictionary:
	var out := {}
	for event: Variant in project.get("events", []):
		if not event is Dictionary or not event.get("nodes") is Array:
			continue
		for node: Variant in event.nodes:
			if node is Dictionary and node.get("kind") == "shot" and node.get("shot") is Dictionary:
				out[[event.get("id"), node.get("id")]] = node
	return out


# 参照を持つシーンの帯（埋め込みの子の中も）。
static func _reference_tracks(shot: Dictionary, depth := 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if depth > Cuts.COMPOSITION_MAX_DEPTH or not shot.get("tracks") is Array:
		return out
	for track: Variant in shot.tracks:
		if not track is Dictionary or track.get("kind") != Cuts.COMPOSITION:
			continue
		if track.has("shot_ref"):
			out.append(track)
		elif track.get("shot") is Dictionary:
			out.append_array(_reference_tracks(track.shot, depth + 1))
	return out


# 親を先頭に、使っている場面を1回ずつ並べる。輪と無い場面は理由を返す。
static func _gather(key: Array, scenes: Dictionary, ids: Dictionary, order: Array, chain: Array) -> String:
	if chain.has(key):
		return "演出の参照が輪になっているため、書き出せません（「%s」）。" % scenes[key].get("title", key[1])
	if ids.has(key):
		return ""
	ids[key] = "s%d" % (ids.size() + 1)
	order.append(key)
	chain.append(key)
	for track: Dictionary in _reference_tracks(scenes[key].shot):
		var ref: Variant = track.shot_ref
		var target: Array = [ref.get("event"), ref.get("node")] if ref is Dictionary else ["", ""]
		if not scenes.has(target):
			return "参照する演出「%s ／ %s」が見つからないため、書き出せません。" % target
		var problem := _gather(target, scenes, ids, order, chain)
		if not problem.is_empty():
			return problem
	chain.pop_back()
	return ""


static func _relink(shot: Dictionary, ids: Dictionary, depth: int) -> void:
	for track: Dictionary in _reference_tracks(shot, depth):
		track.shot_ref = {"event": PACK_ID, "node": ids[[track.shot_ref.event, track.shot_ref.node]]}


static func _retarget(shot: Dictionary, event: String, depth: int) -> void:
	for track: Dictionary in _reference_tracks(shot, depth):
		track.shot_ref = {"event": event, "node": track.shot_ref.node}


# 素材の参照でない所に残ったファイルの場所を返す。packed なら素材の参照も持ち運べる形だけを許す。
static func _unknown_path(data: Dictionary, packed: bool) -> String:
	var copy := data.duplicate(true)
	for ref: Dictionary in Assets._references(copy):
		if packed and not _portable(ref.path):
			return "%s　%s" % [ref.label, ref.path]
		ref.owner[ref.key] = ""
	_shorten_video_names(copy)
	if not packed:
		# 変換済みの動画の元の場所は表示名にしか使わないので、書き出す側も名前だけにする。
		_shorten_video_names(data)
	return _find_path(copy)


static func _shorten_video_names(value: Variant) -> void:
	if value is Dictionary:
		var video: Variant = value.get("video")
		if video is Dictionary and video.get("file") is String and not str(video.get("stream", "")).is_empty():
			video.file = String(video.file).get_file()
		for item: Variant in value.values():
			_shorten_video_names(item)
	elif value is Array:
		for item: Variant in value:
			_shorten_video_names(item)


static func _find_path(value: Variant) -> String:
	if value is String:
		var text: String = value
		if text.begins_with("res://"):
			return text if ".." in text.split("/") else ""
		var file_like := text.get_extension().to_lower() in FILE_EXTENSIONS
		if text.begins_with("user://") or text.begins_with("uid://") or text.begins_with("file://") \
				or (file_like and (text.is_absolute_path() or text.begins_with("./") or ".." in text.replace("\\", "/").split("/"))):
			return text
		return ""
	var items: Array = value.values() if value is Dictionary else (value if value is Array else [])
	for item: Variant in items:
		var found := _find_path(item)
		if not found.is_empty():
			return found
	return ""


# 本体の中の場所か、フォルダーの assets 直下だけを許す。
static func _portable(path: String) -> bool:
	if path.begins_with(Assets.PREFIX):
		return _plain_name(path.trim_prefix(Assets.PREFIX))
	var parts := path.trim_prefix("res://").split("/")
	return not ".." in parts and not "\\" in path and not ":" in path.trim_prefix("res://") \
		and (path.begins_with("res://") or not path.is_absolute_path()) and not path.begins_with(".")


static func _plain_name(leaf: String) -> bool:
	return leaf.is_valid_filename() and leaf == leaf.get_file() and leaf not in [".", ".."]


static func _packed_file(folder: String, leaf: String) -> bool:
	var assets := folder.path_join("assets")
	var parent := DirAccess.open(folder)
	var here := DirAccess.open(assets)
	return parent != null and here != null and not parent.is_link("assets") and not here.is_link(leaf) \
		and FileAccess.file_exists(assets.path_join(leaf))


static func _asset_problem(folder: String, data: Dictionary) -> String:
	var outside := _unknown_path(data.duplicate(true), true)
	if not outside.is_empty():
		return "フォルダーの外を指す場所があるため、取り込めません：" + outside
	for ref: Dictionary in Assets._references(data):
		var path: String = ref.path
		if not path.begins_with(Assets.PREFIX):
			# 本体の素材は、この作品側にも無ければならない。
			var source := Assets._source_path(ref)
			if not Assets._exists(source, ref.get("pack_kind", ref.kind)):
				return "素材が見つかりません：" + path
			continue
		var leaf := path.trim_prefix(Assets.PREFIX)
		if not _packed_file(folder, leaf):
			return "素材が見つかりません：" + path
		if String(ref.get("pack_kind", ref.kind)) != "rig":
			continue
		var rig: Dictionary = Assets._read_rig_revision(folder.path_join("assets").path_join(leaf)).get("data", {})
		if rig.is_empty():
			return "動きのJSONを開けません：" + path
		for field: Dictionary in Assets._rig_fields(rig):
			var image: String = field.path
			if image.begins_with("res://") and not ".." in image.split("/"):
				continue
			if not _plain_name(image) or not _packed_file(folder, image):
				return "動きの部品画像の場所が正しくありません：" + image
	return ""


static func _rig_leaves(path: String) -> Array:
	var out: Array = []
	var rig: Dictionary = Assets._read_rig_revision(path).get("data", {})
	if not rig.is_empty():
		for field: Dictionary in Assets._rig_fields(rig):
			if not String(field.path).begins_with("res://"):
				out.append(field.path)
	return out


static func _has_event(project: Dictionary, id: String) -> bool:
	return project.get("events", []).any(func(event: Variant) -> bool: return event is Dictionary and event.get("id") == id)


static func _refuse(problem: String) -> Dictionary:
	return {"payload": {}, "problem": problem}


static func _random() -> String:
	return Crypto.new().generate_random_bytes(4).hex_encode()


# 自分で作ったフォルダーだけに使う。リンクの先はたどらない。
static func _remove_tree(path: String) -> void:
	var here := DirAccess.open(path)
	if here == null:
		return
	here.include_hidden = true
	for leaf: String in here.get_files():
		here.remove(leaf)
	for leaf: String in here.get_directories():
		if here.is_link(leaf):
			here.remove(leaf)
		else:
			_remove_tree(path.path_join(leaf))
	DirAccess.remove_absolute(path)
