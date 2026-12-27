# AviUtl2 2.1.21a の項目名左クリック。実機で得た並びを保つ。
extends PopupMenu

const Motion := preload("cutscene_motion.gd")
const TimeCurve := preload("cutscene_time_curve.gd")
const Cuts := preload("cutscene_sample.gd")
const MenuOrder := preload("cutscene_menu_order.gd")
const Refs := preload("cutscene_reference.gd")
const FieldDialog := preload("cutscene_field_dialog.gd")
const Alias := preload("cutscene_alias.gd")
const BandPoints := preload("cutscene_band_points.gd")
const Scripts := preload("cutscene_motion_scripts.gd")
# 移動方法のエイリアスの項目番号。元の項目の番号と重ならない値から振る。
const ALIAS_ID := 1000
# 移動方法スクリプト（*.tra2）の項目番号と、その設定（--param・--speed）の項目番号。
const SCRIPT_ID := 3000
const SCRIPT_SETTINGS_ID := 2999
const SCRIPT_SETTINGS_LABEL := "スクリプトの設定"
const REFERENCE_HINT := "例：above.X + 100（上の段の物の X に 100 を足す）。$ は自分の項目、layer2.X は 2段目の物の X。関数は @max(X, 0) のように @ を付けます。空にすると参照式を外します。"
const AXES := ["x", "y", "z"]
const ITEMS := [
	["移動無し", "fixed"], ["直線移動", "linear"], ["直線移動(時間制御)", "linear_curve"],
	["直線移動(回転)", "linear_rot"], ["補間移動", "spline"], ["補間移動(時間制御)", "spline_curve"],
	["補間移動(回転)", "spline_rot"], ["ランダム移動", "random"], ["瞬間移動", "step"],
	["移動量指定", "rate"], ["反復移動", "repeat"], ["回転", "rotate"],
	["グループ化 [X,Y,Z]", "group"], ["参照式", "reference"], ["エイリアスを作成", "alias"],
]

var board: Variant
var prop: String
var source: Dictionary
var targets: Array[String] = []
var grouped := false


static func interval(keys: Array, at: float) -> int:
	var left := 0
	while left + 2 < keys.size() and float(keys[left + 1][0]) <= at:
		left += 1
	return left


# 設定欄下部の移動方法と同じ既定値を使う。
static func set_method(key: Array, method: String) -> void:
	if key.size() >= 3 and key[2] == method:
		return
	# 時間制御の曲線は帯の time_curves にあるので、時間制御の方法どうしで切り替えても残る。
	key.resize(4 if method in Motion.WITH_SETTINGS else 3)
	key[2] = method
	match method:
		"curve": key[3] = Motion.DEFAULT_HANDLES.duplicate()
		"rotate": key[3] = {"degrees": Motion.ROTATE_DEGREES}
		"rate": key[3] = {"rate": 90.0, "unit": "second"}
		"random": key[3] = {"interval": 0.1, "seed": 7, "range": 0.0}
		"repeat": key[3] = {"period": 1.0, "range": 0.0}


func setup(editor: Control, property: String) -> void:
	board = editor
	prop = property
	source = board._current()
	name = &"StoryMovementMenu"
	_style_menu()
	var lanes: Dictionary = source.get("keys", {})
	var keys: Array = lanes.get(prop, [])
	var method := "fixed" if keys.is_empty() else Motion._method(keys[interval(keys, board._key_time(source))])
	var script := "" if keys.is_empty() else Motion.script_name(keys[interval(keys, board._key_time(source))])
	var channels: Array = board._current_channels()
	if prop in AXES:
		for axis: String in AXES:
			if channels.has(axis):
				targets.append(axis)
		# 既に別々に動いている軸を、初回操作でまとめて上書きしない。
		var untouched := targets.all(func(axis: String) -> bool: return lanes.get(axis, []).is_empty())
		grouped = targets.size() > 1 and board._movement_groups.get(source.id, untouched)
	var can_group := targets.size() > 1
	if not grouped:
		targets.assign([prop])
	var locked: bool = source.get("locked", false)
	for i in ITEMS.size():
		var action: String = ITEMS[i][1]
		if action == "group" and prop not in AXES:
			continue
		if not action.is_empty() and action != "alias":
			add_check_item(ITEMS[i][0], i)
			set_item_checked(item_count - 1, grouped if action == "group" else method == action)
		else:
			add_item(ITEMS[i][0], i)
		var single := action == "group" and not can_group
		if action == "reference":
			# 参照式を付けている項目には印を付ける。
			set_item_checked(item_count - 1, source.get(Refs.FIELD, {}).has(prop))
			single = not Refs.can_use(source, prop)
		set_item_disabled(item_count - 1, locked or action.is_empty() or single)
		if action == "rotate":
			_add_scripts(script, locked)
	MenuOrder.arrange(self, "movement")
	if not locked:
		_add_aliases()
	id_pressed.connect(_choose)


# 作品のフォルダの scripts/*.tra2 を「回転」の後に並べる。今の区間がスクリプトで、設定値か加速・減速を持つなら
# 「スクリプトの設定」も出す。【未確認】AviUtl2 で一覧のどこに並ぶか・設定の開き方は実機で未確認。
func _add_scripts(current: String, locked: bool) -> void:
	var list := Scripts.entries()
	for i in list.size():
		add_check_item(String(list[i].name), SCRIPT_ID + i)
		set_item_metadata(item_count - 1, String(list[i].name))
		set_item_checked(item_count - 1, current == list[i].name)
		set_item_disabled(item_count - 1, locked)
	var entry := Scripts.find(current) if not current.is_empty() else {}
	if not entry.is_empty() and (not entry.params.is_empty() or entry.speed != null):
		add_item(SCRIPT_SETTINGS_LABEL, SCRIPT_SETTINGS_ID)
		set_item_disabled(item_count - 1, locked)


# 作った移動方法のエイリアスを最後に並べる。ラベルは階層（\ で区切ると多階層）。
# 【未確認】AviUtl2 で一覧のどこに並ぶかは実機で未確認。
func _add_aliases() -> void:
	var list := Alias.entries(Alias.TRACK)
	if list.is_empty():
		return
	add_separator()
	var folders := {}
	for i in list.size():
		var parent: PopupMenu = self
		var path := ""
		for part: String in String(list[i].label).split("\\", false):
			path += "\\" + part
			if not folders.has(path):
				var child := PopupMenu.new()
				child.id_pressed.connect(func(id: int) -> void: id_pressed.emit(id))
				parent.add_submenu_node_item(part, child)
				folders[path] = child
			parent = folders[path]
		parent.add_item(list[i].name, ALIAS_ID + i)
		parent.set_item_metadata(parent.item_count - 1, list[i].path)


func _choose(id: int) -> void:
	var found := MenuOrder.find(self, id)
	if found.is_empty() or found[0].is_item_disabled(found[1]) or board.shot.is_empty():
		return
	if not is_same(board._current(), source) or source.get("locked", false):
		return
	if id == SCRIPT_SETTINGS_ID:
		open_script_settings(board, source, prop, targets)
		return
	if id >= SCRIPT_ID:
		_use_script(String(MenuOrder.metadata(self, id)))
		return
	if id >= ALIAS_ID:
		_use_alias(String(MenuOrder.metadata(self, id)))
		return
	var method: String = ITEMS[id][1]
	if method == "reference":
		open_reference(board, source, prop)
		return
	if method == "alias":
		_create_alias()
		return
	if method == "group":
		board._movement_groups[source.id] = not grouped
		if board._curve_panel.curve_channel in AXES:
			board._curve_panel.refresh_curve_caption()
		return
	_set_method_all(method)


# 今の区間の移動方法と設定を、移動方法のエイリアスとして書く。
func _create_alias() -> void:
	var keys: Array = source.get("keys", {}).get(prop, [])
	var method := "fixed"
	var settings: Variant = null
	if not keys.is_empty():
		var key: Array = keys[interval(keys, board._key_time(source))]
		method = Motion._method(key)
		if key.size() >= 4:
			settings = key[3].duplicate(true) if key[3] is Dictionary or key[3] is Array else key[3]
	var reserved := {}
	for item: Array in ITEMS:
		reserved[item[0]] = true
	Alias.open_dialog(board, Alias.TRACK, reserved, Alias.save_track.bind(method, settings, reserved), "", Alias.TRACK_LABEL)


# 移動方法のエイリアスを今の項目に使う。読めない・この項目に使えない設定なら何もしない。
func _use_alias(path: String) -> void:
	var stored := Alias.load_track(path)
	var method: String = stored.get("method", "")
	var settings: Variant = stored.get("settings")
	var usable := method == "fixed" or (Motion.is_method(method) and method not in ["in", "out", "inout", "ignore_mid"])
	if usable and settings != null:
		usable = method in Motion.WITH_SETTINGS + ["linear_rot", "spline_rot"] and Motion.valid_settings(method, settings).is_empty()
	elif usable and method in Motion.ENDLESS:
		usable = false
	if not usable:
		board._show_track_status("エイリアスの読み込みに失敗しました。")
		return
	_set_method_all(method, settings)


# 移動方法スクリプトを今の区間に付ける。同じスクリプトを選び直した時は設定値をそのまま残す。
func _use_script(name: String) -> void:
	var entry := Scripts.find(name)
	if entry.is_empty():
		board._show_track_status("移動方法スクリプトが見つかりません。")
		return
	var keys: Array = source.get("keys", {}).get(prop, [])
	if not keys.is_empty() and Motion.script_name(keys[interval(keys, board._key_time(source))]) == name:
		return
	_set_method_all(Motion.SCRIPT, Scripts.default_settings(entry))


# 「スクリプトの設定」の入力窓。--param の値（チェックは 0 か 1、リストは選択肢の値）と加速・減速（0 か 1）。
# OK で、同じスクリプトが続く区間のキー全部（連動している軸も）に書き、履歴には一度だけ積む。
static func open_script_settings(editor: Control, track: Dictionary, property: String, axes: Array) -> Window:
	var keys: Array = track.get("keys", {}).get(property, [])
	if keys.is_empty():
		return null
	var key: Array = keys[interval(keys, editor._key_time(track))]
	var entry := Scripts.find(Motion.script_name(key))
	if entry.is_empty():
		return null
	var settings: Dictionary = key[3]
	var values: Array = settings.get("params", [])
	var rows := []
	var hints := []
	for i in entry.params.size():
		var param: Dictionary = entry.params[i]
		var value := float(values[i]) if i < values.size() else float(param.value)
		rows.append([String(param.label), _number_text(value)])
		if param.kind == "check":
			hints.append("%s：0 か 1" % param.label)
		elif param.kind == "select":
			hints.append("%s：%s" % [param.label, " / ".join(param.choices.map(func(c: Array) -> String: return "%s=%s" % [c[0], _number_text(c[1])]))])
	if entry.speed != null:
		rows.append(["加速", "1" if settings.get("accel", false) else "0"])
		rows.append(["減速", "1" if settings.get("decel", false) else "0"])
	var dialog := FieldDialog.new()
	dialog.name = &"StoryScriptSettingsDialog"
	dialog.open(editor, SCRIPT_SETTINGS_LABEL, rows, _set_script_settings.bind(editor, track, property, axes, entry), "　".join(hints))
	return dialog


static func _number_text(value: float) -> String:
	return str(int(value)) if value == floorf(value) and absf(value) < 1e9 else str(value)


static func _set_script_settings(texts: Array[String], editor: Control, track: Dictionary, property: String, axes: Array, entry: Dictionary) -> String:
	if not is_same(editor._current(), track) or track.get("locked", false):
		return ""
	var params := []
	for i in entry.params.size():
		var param: Dictionary = entry.params[i]
		var text := texts[i].strip_edges()
		if not text.is_valid_float() or absf(text.to_float()) > Scripts.PARAM_RANGE:
			return "%sには数を入れてください。" % param.label
		var value := text.to_float()
		if param.kind == "check" and value not in [0.0, 1.0]:
			return "%sは 0 か 1 です。" % param.label
		if param.kind == "select" and not param.choices.is_empty() and not param.choices.any(func(c: Array) -> bool: return float(c[1]) == value):
			return "%sは選択肢の値から選んでください。" % param.label
		params.append(value)
	var flags := {}
	if entry.speed != null:
		for j in 2:
			var text := texts[entry.params.size() + j].strip_edges()
			if text not in ["0", "1"]:
				return "加速・減速は 0 か 1 です。"
			flags["accel" if j == 0 else "decel"] = text == "1"
	editor._finish_current_gesture()
	var before: Dictionary = editor._edit_view()
	var at: float = editor._key_time(track)
	var changed := false
	for axis: Variant in (axes if not axes.is_empty() else [property]):
		var lane: Variant = track.get("keys", {}).get(axis)
		if not lane is Array or lane.is_empty():
			continue
		var index := interval(lane, at)
		if Motion.script_name(lane[index]) != entry.name:
			continue
		var run := Motion._run(lane, index)
		for k in range(run.x, run.y):
			var settings: Dictionary = lane[k][3]
			settings["params"] = params.duplicate()
			settings.merge(flags, true)
			changed = true
	if changed:
		editor._rebuild()
		editor._changed("スクリプトの設定を変更", before)
	return ""


func _set_method_all(method: String, settings: Variant = null) -> void:
	var channels: Dictionary = Cuts.channels_for(source)
	for target in targets:
		if not channels.has(target):
			return
	board._finish_current_gesture()
	var before: Dictionary = board._edit_view()
	var at: float = board._key_time(source)
	if grouped:
		board._movement_groups[source.id] = true
	for target in targets:
		_apply(target, method, channels[target], at)
		var moved: Array = source.get("keys", {}).get(target, [])
		if settings != null and not moved.is_empty():
			var key: Array = moved[interval(moved, at)]
			key.resize(4)
			key[3] = settings.duplicate(true) if settings is Dictionary or settings is Array else settings
	board.channel = prop
	board._key_selection.clear()
	var lane: Array = source.get("keys", {}).get(prop, [])
	board.selected_key = -1 if lane.is_empty() else interval(lane, at)
	board._rebuild()
	board._changed("移動方法を変更", before)
	if method in Motion.TIMED and board._curve_panel.auto_open:
		board._panel_layout._set_open("curve", true)


# 参照式の入力窓。OK で帯の ref_expr に書き、空なら外す。履歴には一度だけ積む。
static func open_reference(editor: Control, track: Dictionary, property: String) -> Window:
	var dialog := FieldDialog.new()
	dialog.name = &"StoryReferenceDialog"
	var current: String = track.get(Refs.FIELD, {}).get(property, "")
	dialog.open(editor, "参照式", [["参照式", current]], _set_reference.bind(editor, track, property), REFERENCE_HINT)
	return dialog


static func _set_reference(values: Array[String], editor: Control, track: Dictionary, property: String) -> String:
	if not is_same(editor._current(), track) or track.get("locked", false):
		return ""
	var text := values[0]
	if not text.is_empty():
		var reason := Refs.check(editor.shot, track, text)
		if not reason.is_empty():
			return reason
	var formulas: Dictionary = track.get(Refs.FIELD, {})
	if formulas.get(property, "") == text:
		return ""
	editor._finish_current_gesture()
	var before: Dictionary = editor._edit_view()
	if text.is_empty():
		formulas.erase(property)
		if formulas.is_empty():
			track.erase(Refs.FIELD)
	else:
		track.get_or_add(Refs.FIELD, {})[property] = text
	editor._rebuild()
	editor._changed("参照式を変更", before)
	return ""


func _apply(target: String, method: String, fallback: Variant, at: float) -> void:
	var keys: Array = source.get("keys", {}).get(target, [])
	if method == "fixed":
		if not keys.is_empty():
			var value: float = board._property_at(source, target, fallback, at)
			var limits: Array = board._property_row_range(source, target, board._base_value(source, target, fallback))
			value = clampf(value, limits[0], limits[1])
			source.keys.erase(target)
			board._write_playhead_number(source, target, value, at, [], -1)
		return
	if keys.size() == 1 and method in Motion.ENDLESS and Motion._method(keys[0]) == method:
		return
	if keys.size() < 2:
		var origin := Cuts.key_origin(source)
		var first := float(source.start) - origin
		var last := float(source.end) - origin
		if keys.is_empty():
			var value: float = board._base_value(source, target, fallback)
			keys.append([first, value, "linear"])
		if float(keys[0][0]) < last - 0.00051:
			keys.append([last, keys[0][1], "linear"])
		else:
			keys.push_front([first, keys[0][1], "linear"])
		source.get_or_add("keys", {})[target] = keys
	# 中間点ごとに値を持てるよう、中間点の時刻にもキーを置く（見た目は変わらない）。
	BandPoints.fill_keys(source, target)
	keys = source.keys[target]
	var key: Array = keys[interval(keys, at)]
	# メニューで既定の直線を選び直しても、方法の書き足しだけでやり直しを失わない。
	if key.size() == 2 and method == "linear":
		return
	var was_timed := Motion._method(key) in Motion.TIMED
	set_method(key, method)
	# オプション「時間制御へ変更した時に中間点と制御点のリンクを有効にする」。
	var panel: Variant = board.get("_curve_panel")
	if method in Motion.TIMED and not was_timed and panel != null and panel.link_on_change:
		TimeCurve.set_link(source, Motion.curve_channel(target, method), true)


func _style_menu() -> void:
	var face := StyleBoxFlat.new()
	face.bg_color = Color("f9f9f9")
	face.border_color = Color("d4d4d4")
	face.set_border_width_all(1)
	face.set_corner_radius_all(7)
	face.set_content_margin_all(6)
	add_theme_stylebox_override("panel", face)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color("eeeeee")
	hover.set_corner_radius_all(4)
	add_theme_stylebox_override("hover", hover)
	add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
	add_theme_font_size_override("font_size", 18)
	add_theme_constant_override("v_separation", 10)
	add_theme_constant_override("h_separation", 12)
	add_theme_color_override("font_color", Color.BLACK)
	add_theme_color_override("font_hover_color", Color.BLACK)
	add_theme_color_override("font_disabled_color", Color("999999"))
	var mark := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	mark.fill(Color.TRANSPARENT)
	add_theme_icon_override("unchecked", ImageTexture.create_from_image(mark))
	for x in range(2, 16):
		var y: int = 13 - absi(x - 6)
		mark.fill_rect(Rect2i(x, y, 1, 2), Color.BLACK)
	add_theme_icon_override("checked", ImageTexture.create_from_image(mark))
