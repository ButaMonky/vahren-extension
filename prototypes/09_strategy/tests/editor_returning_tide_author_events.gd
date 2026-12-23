# 同じ新規作品に見本の章と演出を作り、生成IDに対応する参照と素材を照合する。
extends "res://tests/editor_returning_tide_author_roster.gd"

const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Terms := preload("res://scripts/editor/editor_terms.gd")
const MANIFEST := "検証の対応.json"
const NEXT_LABEL := {"dialogue": "クリック後", "shot": "次の場面", "lua_effect": "変更した後"}
const RESULT_LABEL := {"win": "勝った後", "lose": "負けた後",
	"retreat": "撤退した後", "timeout": "時間切れの後"}
var _chapter_ids := {}
var _node_ids := {}


func _author_additional_content(editor: Node) -> bool:
	if not await super._author_additional_content(editor) or not _press(editor, "イベントを作る"):
		return false
	var events = editor.get_child(editor.get_child_count() - 1)
	for chapter: Dictionary in _reference.events:
		if not _create_chapter(events, chapter):
			return false
		await process_frame
	for i in _reference.events.size():
		var chapter: Dictionary = _reference.events[i]
		events.select_event(i)
		var wired := _pick_text(_field(events._fields, "最初の場面"), _scene_label(chapter, chapter.start))
		_set_intro(events._fields, chapter.id)
		for node: Dictionary in chapter.nodes:
			_select_scene(events, chapter, node.id)
			wired = _edit_scene(events, chapter, node) and wired
		if not _check(wired, chapter.id + " の開始場面と全分岐を画面の接続欄で指定する"):
			return false
		await process_frame
	# 同名の章も編集中は区別し、接続をIDで保存した後に見本の表示名を戻す。
	for i in _reference.events.size():
		events.select_event(i)
		_edit_line(events._fields, "イベント名", _reference.events[i].name)
	var capture := OS.get_environment("VAHREN_TIDE_AUTHOR_EVENTS_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		var chapter: Dictionary = _reference.events[2]
		events.select_event(2)
		_select_scene(events, chapter, "w_fortress_rise")
		events._shot.seek(2.0)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "浮上の演出と時間軸を画面に記録する")
	_press(events, "地図に戻る")
	await process_frame
	return true


func _create_chapter(events, chapter: Dictionary) -> bool:
	if not _press(events, "イベントを足す"):
		return false
	_chapter_ids[chapter.id] = events._event().id
	_edit_line(events._fields, "イベント名", _chapter_label(chapter))
	var ids := {}
	# 選択中の直後へ場面を足すと結末の行番号が変わるので、最初からある場面はIDを覚える。
	var defaults := {}
	for scene: Dictionary in events._event().nodes:
		defaults[scene.kind] = scene.id
	for node: Dictionary in chapter.nodes:
		if defaults.has(node.kind):
			var original_id: String = defaults[node.kind]
			var scenes: Array = events._event().nodes
			events.select_node(scenes.find_custom(func(scene: Dictionary) -> bool: return scene.id == original_id))
			defaults.erase(node.kind)
		elif not _pick_id(events._new_kind, node.kind) or not _press(events, "場面を足す"):
			return false
		var selected: Dictionary = events._node()
		if selected.get("kind") != node.kind or not _edit_line(events._fields, "場面名", node.get("title", node.id)):
			return false
		ids[node.id] = selected.id
	_node_ids[chapter.id] = ids
	return true


func _chapter_label(chapter: Dictionary) -> String:
	return "%s（%s）" % [chapter.name, chapter.id]


func _scene_label(chapter: Dictionary, id: String) -> String:
	var node := _entry(chapter.nodes, id)
	return "%s　%s" % [Flow.NODE_KINDS[node.kind], node.get("title", node.id)]


func _select_scene(events, chapter: Dictionary, id: String) -> void:
	var actual: Array = events._event().nodes
	var chosen: String = _node_ids[chapter.id][id]
	events.select_node(actual.find_custom(func(node: Dictionary) -> bool: return node.id == chosen))


func _set_intro(fields: Container, chapter: String) -> void:
	for side: Dictionary in _reference.factions:
		if _reference.intro_events.get(side.id) != chapter:
			continue
		for control: CheckBox in fields.find_children("*", "CheckBox", false, false):
			if control.text == side.name + " で始めたときに開く":
				control.button_pressed = true


func _edit_scene(events, chapter: Dictionary, node: Dictionary) -> bool:
	var fields: Container = events._fields
	if NEXT_LABEL.has(node.kind):
		if not _pick_text(_field(fields, NEXT_LABEL[node.kind]), _scene_label(chapter, node.next)):
			return false
	match node.kind:
		"dialogue":
			_edit_line(fields, "話し手", node.get("speaker", ""))
			_edit_area(fields, "会話", node.text)
		"choice":
			_edit_area(fields, "質問", node.text)
			for i in range(1, node.options.size()):
				_press(events, "選択肢を足す")
			var values := _matching_fields(fields, "Luaで使う値")
			var destinations := _matching_fields(fields, "選んだ先")
			for i in node.options.size():
				var choice: Dictionary = node.options[i]
				_edit_line(fields, "選択肢 %d" % (i + 1), choice.label)
				_set_text(values[i], choice.value)
				if not _pick_text(destinations[i], _scene_label(chapter, choice.next)):
					return false
		"branch", "lua_effect":
			var id := "ScenarioConditionLua" if node.kind == "branch" else "ScenarioEffectLua"
			var code := fields.find_child(id, true, false) as CodeEdit
			code.text = _translated_lua(node.lua)
			code.text_changed.emit()
			if node.kind == "branch":
				return _pick_text(_field(fields, "成立したとき"), _scene_label(chapter, node.yes)) \
					and _pick_text(_field(fields, "不成立のとき"), _scene_label(chapter, node.no))
		"battle":
			_edit_line(fields, "出撃待ちの目標", node.objective)
			_edit_area(fields, "出撃前に表示", node.text)
			if not _pick_text(_field(fields, "出撃先"), _entry(_reference.bases, node.base).name):
				return false
			for result: String in RESULT_LABEL:
				if node.has(result) and not _pick_text(_field(fields, RESULT_LABEL[result]), _scene_label(chapter, node[result])):
					return false
		"end":
			_edit_area(fields, "結末", node.text)
			if node.has("next_event"):
				var destination := "この結末で終える" if String(node.next_event).is_empty() \
					else _chapter_label(_entry(_reference.events, node.next_event))
				return _pick_text(_field(fields, "この結末の次章"), destination)
		"shot":
			return _author_shot(events._shot, node.shot)
	return true


func _matching_fields(panel: Container, label: String) -> Array[Control]:
	var nodes := panel.get_children()
	var result: Array[Control] = []
	for i in range(nodes.size() - 1):
		if nodes[i] is Label and nodes[i].text == label:
			result.append(nodes[i + 1])
	return result


# 割り当てられた拠点・勢力のIDだけを、見本のLua本文中の引用文字列から置き換える。
func _translated_lua(source: String) -> String:
	var ids := _made_bases.merged(_made_factions)
	for id: String in ids:
		for quote in ["'", '"']:
			source = source.replace(quote + id + quote, quote + ids[id] + quote)
	return source


func _author_shot(shot, sample: Dictionary) -> bool:
	if not _open_aux_bars(shot):
		return false
	_length_field(shot._fields).value = sample.duration
	for marker: Dictionary in sample.markers:
		shot.seek(marker.time)
		shot.find_child("TimelineMarkerAdd", true, false).pressed.emit()
		var name := shot.find_child("TimelineMarkerName", true, false) as LineEdit
		name.text = marker.name
		name.text_submitted.emit(marker.name)
	for track: Dictionary in sample.tracks:
		shot.add_track(track.kind)
		var fields: Container = shot._fields
		_edit_line(fields, "トラック名", track.id)
		fields.find_child("StoryTrackStart", true, false).value = track.start
		fields.find_child("StoryTrackEnd", true, false).value = track.end
		if track.has("source"):
			_edit_line(fields, "素材ファイル", track.source)
		for property: String in track.get("properties", {}):
			if _set_dedicated_text_field(fields, track, property):
				continue
			if not _pick_track_channel(shot, property):
				return false
			_set_property(_field(fields, shot._row_title(shot.channel, shot._current())),
				_panel_number(track.kind, property, track.properties[property]))
		for property: String in track.get("keys", {}):
			if not _pick_track_channel(shot, property):
				return false
			var keys: Array = track.keys[property]
			var final: Array = keys.back()
			# 旧データは次の点がないキーにも補間名を保存していた。
			var temporary_end: bool = final[2] != "linear"
			var extra_at := float(track.start) + float(final[0]) + 0.05
			if temporary_end:
				if extra_at > sample.duration:
					_length_field(fields).value = extra_at
				if extra_at > track.end:
					fields.find_child("StoryTrackEnd", true, false).value = extra_at
				shot.seek(extra_at)
				fields.find_child("StoryAddChannelKey", true, false).pressed.emit()
			for index in range(keys.size() - 1, -1, -1):
				var key: Array = keys[index]
				shot.seek(float(track.start) + float(key[0]))
				fields.find_child("StoryAddChannelKey", true, false).pressed.emit()
				_set_property(_field(fields, "キーの値"), _panel_number(track.kind, property, key[1]))
				if key[2] != "linear":
					var method := fields.find_child("StoryMotionMethod", true, false) as OptionButton
					if not _pick_text(method, Terms.text("motion." + String(key[2]))):
						return false
			if temporary_end:
				shot.seek(extra_at)
				fields.find_child("StoryAddChannelKey", true, false).pressed.emit()
				if not _press(fields, "このキーを消す"):
					return false
				fields.find_child("StoryTrackEnd", true, false).value = track.end
				if extra_at > sample.duration:
					_length_field(fields).value = sample.duration
	return true


# 立ち絵と文字の位置の欄は画面の中央が 0（#2459）。作品に入る値は左上が 0 のまま。
func _panel_number(kind: String, property: String, stored: Variant) -> Variant:
	if kind in ["portrait", "text"] and property in ["x", "y"]:
		return float(stored) - (960.0 if property == "x" else 540.0)
	return stored


const ALIGN_LABEL := {"center": "中央", "left": "左"}


# 秒とフレームが並ぶ欄では、秒の欄（先頭）を操作する。
func _length_field(fields: Container) -> SpinBox:
	var row := _field(fields, "演出の長さ")
	return row.get_child(0) as SpinBox


# テキストの帯の本文・揃え・名前の板の色は、専用の欄で入れる（項目の一覧には出ない）。
func _set_dedicated_text_field(fields: Container, track: Dictionary, property: String) -> bool:
	if track.kind != "text" or not property in ["text", "align", "name_plate_color"]:
		return false
	var value: Variant = track.properties[property]
	match property:
		"text":
			var body := fields.find_child("TextBody", true, false) as TextEdit
			body.text = String(value)
			body.text_changed.emit()
		"align":
			var picker := fields.find_child("TextAlign", true, false) as OptionButton
			_check(_pick_text(picker, ALIGN_LABEL.get(String(value), "")), "テキストの揃え " + String(value) + " を画面の欄で選ぶ")
		"name_plate_color":
			var color := fields.find_child("TextNamePlate", true, false) as ColorPickerButton
			_check(color != null, "名前の板の色の欄がある")
			if color != null:
				_set_property(color, value)
	return true


func _pick_track_channel(shot, channel: String) -> bool:
	var name: String = shot._property_title(channel, shot.shot.tracks[shot.selected].kind)
	return _pick_text(_field(shot._fields, "項目"), name)


func _set_property(control: Control, value: Variant) -> void:
	if control is ColorPickerButton:
		control.color = Color(value)
		control.color_changed.emit(control.color)
	elif control is TextEdit:
		control.text = value
		control.text_changed.emit()
	else:
		if is_equal_approx(control.value, float(value)):
			control.set_value_no_signal(float(value) - float(control.step))
		control.value = value


func _assert_additional_content(data: Dictionary, stage: String) -> void:
	super._assert_additional_content(data, stage)
	_check(data.events.size() == 10 and data.events.reduce(func(total: int, chapter: Dictionary) -> int:
		return total + chapter.nodes.size(), 0) == 80, stage + "：10章80場面を保持する")
	for side: String in _reference.intro_events:
		_check(data.intro_events[_made_factions[side]] == _chapter_ids[_reference.intro_events[side]],
			stage + "：" + side + " の序章を保持する")
	for example: Dictionary in _reference.events:
		var chapter := _entry(data.events, _chapter_ids[example.id])
		_check(chapter.name == example.name and chapter.start == _node_ids[example.id][example.start],
			stage + "：" + example.id + " の名前と開始場面")
		for sample: Dictionary in example.nodes:
			var scene := _entry(chapter.nodes, _node_ids[example.id][sample.id])
			_check(_compare_scene(example.id, sample, scene), stage + "：" + sample.id + " の設定と分岐")


func _compare_scene(chapter: String, sample: Dictionary, scene: Dictionary) -> bool:
	var expected := sample.duplicate(true)
	var ids: Dictionary = _node_ids[chapter]
	expected.erase("shot")
	expected.id = ids[sample.id]
	for key in ["yes", "no", "next", "win", "lose", "retreat", "timeout"]:
		if expected.has(key):
			expected[key] = ids[sample[key]]
	if expected.has("next_event") and not String(expected.next_event).is_empty():
		expected.next_event = _chapter_ids[sample.next_event]
	if expected.has("base"):
		expected.base = _made_bases[sample.base]
	if expected.has("lua"):
		expected.lua = _translated_lua(sample.lua)
	if expected.has("options"):
		for option: Dictionary in expected.options:
			option.next = ids[option.next]
	if not _same_values(expected, scene):
		return false
	return not sample.has("shot") or _compare_shot(sample.shot, scene.shot)


func _compare_shot(sample: Dictionary, scene: Dictionary) -> bool:
	if not is_equal_approx(float(sample.duration), float(scene.duration)) \
			or sample.tracks.size() != scene.tracks.size() or not _shot_values_match(sample.markers, scene.get("markers", [])):
		return false
	for i in sample.tracks.size():
		var track: Dictionary = sample.tracks[i].duplicate(true)
		var actual: Dictionary = scene.tracks[i]
		track.title = track.id
		track.erase("id")
		# 書き出しで素材のファイル名が変わるので、参照の中身は開き直して別途確認する。
		track.erase("source")
		if not _shot_values_match(track, actual):
			return false
	return true


# 時刻や不透明度は小数の表示値を比較し、キーの個数とイージングも照合する。
func _shot_values_match(expected: Variant, actual: Variant) -> bool:
	if expected is Dictionary:
		if not actual is Dictionary:
			return false
		for key in expected:
			if not actual.has(key) or not _shot_values_match(expected[key], actual[key]):
				return false
		return true
	if expected is Array:
		if not actual is Array or expected.size() != actual.size():
			return false
		for i in expected.size():
			if not _shot_values_match(expected[i], actual[i]):
				return false
		return true
	if expected is float or expected is int:
		return (actual is float or actual is int) and is_equal_approx(float(expected), float(actual))
	return expected == actual


func _play_received_package(folder: String) -> void:
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_reference = Loader.load_json(REFERENCE)
	var manifest: Dictionary = Loader.load_json(folder.path_join(MANIFEST))
	var path := folder.path_join(SCENARIO_FILE)
	var has_ids := ["bases", "factions", "chapters", "nodes"].all(
		func(key: String) -> bool: return manifest.get(key) is Dictionary)
	if not _check(has_ids and FileAccess.file_exists(path), "受領した配布作品とID対応を開く"):
		return
	_made_bases = manifest.bases
	_made_factions = manifest.factions
	_chapter_ids = manifest.chapters
	_node_ids = manifest.nodes
	await _verify_exported_play(path)


func _verify_exported_play(path: String) -> void:
	var author := preload("res://scripts/strategy/scenario_authoring.gd").new()
	if not _check(author.open(path) == OK and author.asset_issues().is_empty(), "書き出した作品の章と演出素材を開く"):
		return
	for example: Dictionary in _reference.events:
		var chapter := _entry(author.data.events, _chapter_ids[example.id])
		for sample: Dictionary in example.nodes:
			if not sample.has("shot"):
				continue
			var scene := _entry(chapter.nodes, _node_ids[example.id][sample.id])
			for i in sample.shot.tracks.size():
				var track: Dictionary = sample.shot.tracks[i]
				if track.has("source"):
					var got: String = scene.shot.tracks[i].source
					_check(FileAccess.file_exists(got) and FileAccess.get_sha256(got) == FileAccess.get_sha256(track.source),
						example.id + " の浮上演出を元と同じPNGから読む")
	await super._verify_exported_play(path)
