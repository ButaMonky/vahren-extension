extends RefCounted
# #1185：演出を参照する帯で、出演者1役の絵を差し替える。
# 差し替えと足りない物の一覧を作る計算と、帯の設定欄を置く。

# 選んだ立ち絵は、素材を決めるまで作品に書かず、この編集画面だけで覚える。
const PICKS := &"cast_picks"
const LOST := "差し替える立ち絵が見つかりません"


static func _portraits(tracks: Array) -> Array:
	return tracks.filter(func(track: Variant) -> bool:
		return track is Dictionary and track.get("kind") == "portrait")


# from の帯と同じ素材を使う立ち絵の帯（分割した帯も含む）。from が無ければ空。
static func _same_person(tracks: Array, from: String) -> Array:
	var portraits := _portraits(tracks)
	for origin: Dictionary in portraits:
		if origin.get("id") == from:
			var source := str(origin.get("source", ""))
			return portraits.filter(func(track: Dictionary) -> bool: return str(track.get("source", "")) == source)
	return []


# 子の場面を写した後の帯に掛ける。渡された帯を書き換えるので、元の場面は渡さない。
static func apply(tracks: Array, cast: Dictionary) -> void:
	var source := str(cast.get("source", ""))
	if source.is_empty():
		return
	for track: Dictionary in _same_person(tracks, str(cast.get("from", ""))):
		track.source = source


# 差し替えた人が使う名前のうち、代わりの素材に無い物を全部返す。
static func missing(tracks: Array, cast: Dictionary, rig: Dictionary) -> PackedStringArray:
	var used := {"clips": {}, "expressions": {}, "mouths": {}}
	var ids := {}
	for track: Dictionary in _same_person(tracks, str(cast.get("from", ""))):
		ids[track.get("id")] = true
		var properties: Dictionary = track.get("properties", {})
		for prop: String in properties:
			_note(used, prop, properties[prop])
		var keys: Dictionary = track.get("keys", {})
		for prop: String in keys:
			for key: Variant in keys[prop]:
				if key is Array and key.size() > 1:
					_note(used, prop, key[1])
	for track: Variant in tracks:
		if not track is Dictionary or track.get("kind") != "text":
			continue
		var faces: Dictionary = track.get("expressions", {})
		for id: String in faces:
			if ids.has(id):
				_note(used, "expression", faces[id])
		var motion: Dictionary = track.get("line_motion", {})
		if ids.has(motion.get("portrait")):
			_note(used, "clip", motion.get("clip"))
	var result := PackedStringArray()
	for pair: Array in [["clips", "動き"], ["expressions", "表情"], ["mouths", "口"]]:
		for id: String in used[pair[0]]:
			if not rig.get(pair[0], {}).has(id):
				result.append("%s「%s」がありません" % [pair[1], id])
	return result


static func _note(used: Dictionary, prop: String, value: Variant) -> void:
	if not value is String or String(value).is_empty():
		return
	if prop == "clip" or prop.ends_with("_motion"):
		used.clips[value] = true
	elif prop == "expression":
		used.expressions[value] = true
	elif prop == "mouth":
		used.mouths[value] = true


# シーン帯の設定欄。editor はカットエディター。
static func add_settings(editor: Object, track: Dictionary) -> void:
	var fields: Control = editor._fields
	editor._label("出演者の差し替え")
	var ref: Dictionary = track.shot_ref
	var child: Dictionary = editor.Composition.source_shot(editor._project,
		{"event": ref.get("event", ""), "node": ref.get("node", "")})
	var tracks: Array = child.get("tracks", [])
	var cast: Dictionary = track.get("cast", {})
	var picks: Dictionary = editor.get_meta(PICKS, {})
	# 作品に書いていない選択は、今の参照先に無ければ忘れる（欄が行き止まりにならないように）。
	if cast.is_empty() and picks.has(track.get("id")) and _same_person(tracks, str(picks[track.get("id")])).is_empty():
		picks.erase(track.get("id"))
	var from := str(cast.get("from", picks.get(track.get("id"), "")))
	editor._label("差し替える立ち絵")
	var people := OptionButton.new()
	people.name = &"CastFrom"
	fields.add_child(people)
	for other: Dictionary in _portraits(tracks):
		people.add_item("%s（%s）" % [editor.track_title(other), other.id])
		people.set_item_metadata(people.item_count - 1, other.id)
		if other.id == from:
			people.select(people.item_count - 1)
	var lost := not from.is_empty() and _same_person(tracks, from).is_empty()
	if from.is_empty() and people.item_count > 0:
		people.select(0)
		from = people.get_item_metadata(0)
	elif lost:
		people.add_item(from + "（ありません）")
		people.set_item_metadata(people.item_count - 1, from)
		people.select(people.item_count - 1)
	var source := str(cast.get("source", ""))
	if not source.is_empty():
		var now: Label = editor._label("代わりの素材　" + source)
		now.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var controls := {"editor": editor, "track": track, "people": people}
	var choose: Button = editor._button(fields, "代わりの素材を選ぶ…", _choose_source.bind(controls))
	choose.name = &"CastChoose"
	var clear: Button = editor._button(fields, "差し替えをやめる", _clear.bind(controls))
	clear.name = &"CastClear"
	var why := ""
	if child.is_empty():
		why = "参照する演出が見つからないので、差し替えは選べません。先に参照先を選び直してください。"
	elif _portraits(tracks).is_empty():
		why = "参照する演出に立ち絵がないので、差し替えは選べません。"
	elif lost:
		why = LOST + "。元の出演者で出ます。選び直してください。"
	editor._action_state(people, why if _portraits(tracks).is_empty() else "", "参照する演出の中で、差し替える人の立ち絵の帯")
	var choose_reason := why
	if lost:
		choose_reason = LOST + "。先に立ち絵を選び直してください。"
	editor._action_state(choose, choose_reason, "この帯から呼んだときだけ、選んだ人の絵を替えます。")
	editor._action_state(clear, "差し替えていません。" if cast.is_empty() else "", "元の出演者に戻します。")
	var lines := PackedStringArray()
	if not why.is_empty():
		lines.append(why)
	elif not source.is_empty():
		var rig := {}
		if source.get_extension().to_lower() == "json":
			rig = editor._canvas._rig(source)
		if source.get_extension().to_lower() == "json" and rig.is_empty():
			lines.append("代わりの素材を開けません。選び直してください。")
		else:
			var names := missing(tracks, cast, rig)
			if not names.is_empty():
				lines.append_array(names)
				lines.append("無い名前は、素材の基本の姿で出ます。")
	if not lines.is_empty():
		var reason: Label = editor._label("\n".join(lines))
		reason.name = &"CastReason"
		reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	people.item_selected.connect(_choose_person.bind(controls))


static func _choose_person(index: int, controls: Dictionary) -> void:
	var editor: Object = controls.editor
	var track: Dictionary = controls.track
	var from := String(controls.people.get_item_metadata(index))
	var picks: Dictionary = editor.get_meta(PICKS, {})
	picks[track.get("id")] = from
	editor.set_meta(PICKS, picks)
	if not track.has("cast") or track.cast.get("from") == from:
		return
	var before: Dictionary = editor._edit_view()
	track.cast = {"from": from, "source": track.cast.source}
	editor._rebuild.call_deferred()
	editor._changed("差し替える立ち絵を変更", before)


static func _choose_source(controls: Dictionary) -> void:
	var editor: Object = controls.editor
	var chooser := FileDialog.new()
	chooser.name = &"CastSourceDialog"
	chooser.title = "代わりの素材"
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	var patterns := PackedStringArray()
	for extension: String in editor.Canvas.IMAGE_EXTENSIONS:
		patterns.append("*." + extension)
	chooser.add_filter(",".join(patterns), "画像")
	chooser.add_filter("*.json", "動きの文書")
	# 窓を開いた後で欄が作り直されても使えるように、選んだ立ち絵はここで取っておく。
	var from := String(controls.people.get_item_metadata(controls.people.selected))
	chooser.file_selected.connect(_apply_source.bind(editor, controls.track, from, chooser))
	chooser.canceled.connect(chooser.queue_free)
	editor.add_child(chooser)
	chooser.popup_centered_ratio(0.65)


static func _apply_source(path: String, editor: Object, track: Dictionary, from: String, chooser: Node) -> void:
	chooser.queue_free()
	var problem: String = editor.Canvas.asset_problem("portrait", path)
	if not problem.is_empty():
		editor._rebuild()
		editor._label(problem)
		return
	var before: Dictionary = editor._edit_view()
	track.cast = {"from": from, "source": ProjectSettings.localize_path(path)}
	editor._rebuild()
	editor._changed("出演者を差し替え", before)


static func _clear(controls: Dictionary) -> void:
	var editor: Object = controls.editor
	var track: Dictionary = controls.track
	if not track.has("cast"):
		return
	var before: Dictionary = editor._edit_view()
	track.erase("cast")
	editor._rebuild.call_deferred()
	editor._changed("出演者の差し替えをやめる", before)
