extends RefCounted
# #629：立ち絵の帯1本で、部隊が並んで歩く絵を作る（見た目だけ。戦場の部隊は動かさない）。
# 前半は並びと向きの計算（画面なしで動く）、後半は立ち絵の設定欄。
# 立ち絵の帯の "troop" が無ければ、今までの立ち絵のまま。

const Motion := preload("cutscene_motion.gd")
const Clock := preload("cutscene_clock.gd")
const RigView := preload("res://scripts/rig_battle_view.gd")

const DEFAULTS := {"count": 12, "columns": 4, "gap_x": 48, "gap_y": 24,
	"stand": "idle", "move": "walk", "auto_face": true}
const MAX_COUNT := 64
const MAX_COLUMNS := 16
const MAX_GAP := 500
# 動いているかと向きは、この秒数だけ前後の位置で判断する。
const STEP := 1.0 / 60.0
# 歩きの足並みを、並びの番号ごとにずらす秒数。
const PHASE := 0.13
const STILL := 0.001


static func problem(track: Dictionary) -> String:
	if not track.has("troop"):
		return ""
	var troop: Variant = track.troop
	if not troop is Dictionary:
		return "部隊の指定を確認してください。"
	if not _whole(troop.get("count", DEFAULTS.count), 1, MAX_COUNT) \
			or not _whole(troop.get("columns", DEFAULTS.columns), 1, MAX_COLUMNS):
		return "部隊の人数（1～%d）と列の数（1～%d）を確認してください。" % [MAX_COUNT, MAX_COLUMNS]
	for key: String in ["gap_x", "gap_y"]:
		var gap: Variant = troop.get(key, DEFAULTS[key])
		if not (gap is int or gap is float) or not (float(gap) >= 0.0 and float(gap) <= MAX_GAP):
			return "部隊の間隔は0～%dで指定してください。" % MAX_GAP
	if not troop.get("stand", "") is String or not troop.get("move", "") is String \
			or not troop.get("auto_face", true) is bool:
		return "部隊の動きと向きの指定を確認してください。"
	return ""


static func _whole(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and float(value) == floorf(float(value)) \
		and value >= minimum and value <= maximum


static func _value(troop: Dictionary, key: String) -> Variant:
	return troop.get(key, DEFAULTS[key])


# 奥の列から手前の順。全体の中央が、帯の X・Y の位置。間隔は絵の画素（拡大率が掛かる）。
static func members(troop: Dictionary) -> PackedVector2Array:
	var count := clampi(int(_value(troop, "count")), 1, MAX_COUNT)
	var columns := mini(clampi(int(_value(troop, "columns")), 1, MAX_COLUMNS), count)
	var rows := ceili(float(count) / columns)
	var gap := Vector2(float(_value(troop, "gap_x")), float(_value(troop, "gap_y")))
	var result := PackedVector2Array()
	for index in count:
		@warning_ignore("integer_division")
		var row := index / columns
		result.append(Vector2(index % columns - (columns - 1) * 0.5, row - (rows - 1) * 0.5) * gap)
	return result


# at は台本の時刻。seconds は帯のキーの起点からの秒数。
static func state(track: Dictionary, at: float) -> Dictionary:
	var key := at - float(track.get("key_start", track.get("start", 0.0)))
	var troop: Dictionary = track.get("troop", {})
	var facing := String(track.get("properties", {}).get("facing", "near"))
	var facing_keys: Array = track.get("keys", {}).get("facing", [])
	for entry: Array in facing_keys:
		if float(entry[0]) > key + 0.000001:
			break
		facing = String(entry[1])
	var direction := _delta(track, key)
	var moving := direction.length() > STILL
	var mirror := 1.0
	if bool(_value(troop, "auto_face")):
		if not moving:
			direction = _last_delta(track, key)
		if direction.length() > STILL:
			# 戦闘の部隊と同じ決まりを使うため、画面の動きをマスの向きへ直す。
			var grid := Vector2(direction.y * 2.0 + direction.x, direction.y * 2.0 - direction.x)
			mirror = RigView.pose_mirror(grid)
			if facing_keys.is_empty():
				facing = RigView.pose_facing(grid)
	return {"moving": moving, "facing": facing, "mirror": mirror, "seconds": key}


static func _position(track: Dictionary, key: float) -> Vector2:
	var result := Vector2.ZERO
	var keys: Dictionary = track.get("keys", {})
	for axis in 2:
		var prop: String = ["x", "y"][axis]
		var list: Array = keys.get(prop, [])
		if list.is_empty():
			result[axis] = float(track.get("properties", {}).get(prop, 0.0))
		else:
			result[axis] = float(Motion.sample(list, key, track.get("split_group", track.get("id", "")), keys, prop, track))
	return result


static func _delta(track: Dictionary, key: float) -> Vector2:
	return _position(track, key + STEP) - _position(track, key - STEP)


# 止まっているとき、直前に動いていた向きを探す。帯の頭まで動いていなければゼロ。
static func _last_delta(track: Dictionary, key: float) -> Vector2:
	var times: Array[float] = []
	for prop: String in ["x", "y"]:
		for entry: Array in track.get("keys", {}).get(prop, []):
			times.append(float(entry[0]))
	if times.is_empty():
		return Vector2.ZERO
	times.sort()
	var at := minf(key, times.back() + STEP)
	while at > times.front() - STEP:
		var found := _delta(track, at)
		if found.length() > STILL:
			return found
		# 2つのキーの間がずっと同じ場所なら、前のキーまで飛ばす。
		var index := times.bsearch(at) - 1
		if index >= 0 and index + 1 < times.size() and _holds(track, times[index], times[index + 1]):
			at = times[index]
		else:
			at -= STEP
	return Vector2.ZERO


static func _holds(track: Dictionary, from: float, to: float) -> bool:
	var first := _position(track, from)
	for weight: float in [0.25, 0.5, 0.75, 1.0]:
		if not _position(track, lerpf(from, to, weight)).is_equal_approx(first):
			return false
	return true


# 描くための値を frame に付ける。position は帯の位置を読んだ時刻、script_time は時間制御を掛ける前の台本の時刻。
# クリック待ちで台本の時刻が止まっている間は歩かず、止まっているときの動きだけが経過時間で続く。
static func apply(frame: Dictionary, track: Dictionary, position: float, script_time: float, clock: Dictionary) -> void:
	if not track.has("troop"):
		return
	var found := state(track, position)
	var origin := float(track.get("key_start", track.get("start", 0.0)))
	var seconds: float = found.seconds
	if clock.has("e"):
		var runs := bool(track.get("run_during_wait", false))
		if not runs:
			var elapsed := float(clock.e)
			# 本番で目印へ飛んだ後の e には飛ぶ前との差が入るので、先に取り除く。
			if clock.has("scene_time"):
				elapsed = Clock.elapsed_at(clock.stops, clock.waits, float(clock.scene_time))
			var waited := elapsed - Clock.BirthTimeline.new(clock).elapsed_on_arrival(script_time)
			if waited > 0.000001:
				found.moving = false
			# 足の動きは帯の時刻に、クリック待ちで止まっていた秒数を足して進める。
			seconds = Motion.key_time({"run_during_wait": true, "start": track.get("start", 0.0),
				"key_start": origin}, script_time, clock) - script_time + position - origin
	_attach(frame, track, found, seconds)
	# 残像とモーションブラーの絵も、それぞれの時刻の並びで描く。
	for ghost: Dictionary in frame.get("trails", []):
		var ghost_track: Dictionary = ghost.track
		if not ghost_track.has("troop"):
			continue
		var past := state(ghost_track, float(ghost_track.get("key_start", ghost_track.get("start", 0.0))) + float(ghost.offset))
		_attach(ghost, ghost_track, past, seconds + float(ghost.offset) - float(frame.offset))


static func _attach(frame: Dictionary, track: Dictionary, found: Dictionary, seconds: float) -> void:
	var troop: Dictionary = track.troop
	frame["troop"] = {"members": members(troop), "moving": found.moving, "facing": found.facing,
		"mirror": found.mirror, "clip": String(_value(troop, "move" if found.moving else "stand"))}
	frame["troop_seconds"] = seconds


# 1人分の置き場所（絵の中の座標）。左右の反転は足元で行う。
static func member_transform(troop: Dictionary, index: int) -> Transform2D:
	return Transform2D(Vector2(float(troop.mirror), 0.0), Vector2.DOWN, troop.members[index])


static func member_seconds(frame: Dictionary, index: int) -> float:
	return float(frame.troop_seconds) + (index * PHASE if frame.troop.moving else 0.0)


# 1人分の絵の範囲を、部隊全体を囲む範囲へ広げる。
static func rect(troop: Dictionary, single: Rect2) -> Rect2:
	var result := member_transform(troop, 0) * single
	for index in range(1, troop.members.size()):
		result = result.merge(member_transform(troop, index) * single)
	return result


# ---- 立ち絵の設定欄。editor はカットエディター。 ----

static func add_settings(editor: Object, track: Dictionary) -> void:
	var fields: Control = editor._fields
	var enabled := CheckBox.new()
	enabled.name = &"PortraitTroopEnabled"
	enabled.text = "部隊として並べる"
	enabled.tooltip_text = "この立ち絵を人数分並べます。見た目だけで、戦闘の部隊は変わりません。"
	enabled.set_pressed_no_signal(track.has("troop"))
	fields.add_child(enabled)
	var box := VBoxContainer.new()
	box.name = &"PortraitTroopFields"
	fields.add_child(box)
	var controls := {"editor": editor, "track": track, "box": box, "enabled": enabled}
	for spec: Array in [["count", "人数", 1, MAX_COUNT], ["columns", "列の数", 1, MAX_COLUMNS],
			["gap_x", "横の間隔", 0, MAX_GAP], ["gap_y", "縦の間隔", 0, MAX_GAP]]:
		_caption(box, spec[1])
		var input: SpinBox = editor._number_input(float(track.get("troop", {}).get(spec[0], DEFAULTS[spec[0]])),
			spec[2], spec[3], Callable(), 1.0)
		input.name = "PortraitTroop_" + String(spec[0])
		input.value_changed.connect(_set_number.bind(spec[0], controls))
		box.add_child(input)
		controls[spec[0]] = input
	for spec: Array in [["stand", "止まっているときの動き"], ["move", "歩くときの動き"]]:
		_caption(box, spec[1])
		var options := OptionButton.new()
		options.name = "PortraitTroop_" + String(spec[0])
		options.item_selected.connect(_set_clip.bind(spec[0], controls))
		box.add_child(options)
		controls[spec[0]] = options
	var face := CheckBox.new()
	face.name = &"PortraitTroop_auto_face"
	face.text = "進む向きに合わせる"
	face.set_pressed_no_signal(bool(track.get("troop", {}).get("auto_face", true)))
	face.toggled.connect(_set_value.bind("auto_face", controls, "部隊の向きの合わせ方を変更"))
	box.add_child(face)
	controls.auto_face = face
	var note := _caption(box, "")
	note.name = &"PortraitTroopNote"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.note = note
	enabled.toggled.connect(_toggle.bind(controls))
	_refresh(controls)


static func _caption(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


static func _toggle(on: bool, controls: Dictionary) -> void:
	var editor: Object = controls.editor
	var track: Dictionary = controls.track
	var before: Dictionary = editor._edit_view()
	if on:
		track.troop = DEFAULTS.duplicate()
		for key: String in ["count", "columns", "gap_x", "gap_y"]:
			(controls[key] as SpinBox).set_value_no_signal(DEFAULTS[key])
		(controls.auto_face as CheckBox).set_pressed_no_signal(true)
	else:
		track.erase("troop")
	_refresh(controls)
	editor._changed("部隊として並べる設定を変更", before)


static func _set_number(value: float, key: String, controls: Dictionary) -> void:
	_set_value(int(value), key, controls, "部隊の並びを変更")


static func _set_clip(index: int, key: String, controls: Dictionary) -> void:
	_set_value(String((controls[key] as OptionButton).get_item_metadata(index)), key, controls, "部隊の動きを変更")


static func _set_value(value: Variant, key: String, controls: Dictionary, label: String) -> void:
	var editor: Object = controls.editor
	var track: Dictionary = controls.track
	if not track.has("troop") or track.troop.get(key, DEFAULTS[key]) == value:
		return
	var before: Dictionary = editor._edit_view()
	track.troop[key] = value
	_refresh(controls)
	editor._changed(label, before)


static func _refresh(controls: Dictionary) -> void:
	var editor: Object = controls.editor
	var track: Dictionary = controls.track
	var box: Control = controls.box
	box.visible = track.has("troop")
	if not box.visible:
		return
	var troop: Dictionary = track.troop
	var source := String(track.get("source", ""))
	var clips: Dictionary = editor._canvas._rig(source).get("clips", {}) if source.ends_with(".json") else {}
	var notes: PackedStringArray = []
	var why := "" if not clips.is_empty() else "この絵には骨の動きがないので、動きは選べません。絵はそのまま並びます。"
	if not why.is_empty():
		notes.append(why)
	for key: String in ["stand", "move"]:
		var options: OptionButton = controls[key]
		var value := String(_value(troop, key))
		options.clear()
		var ids: Array = clips.keys()
		if not ids.has(value):
			ids.append(value)
			if why.is_empty():
				notes.append("動き「%s」がこの素材にないので、基本の姿勢になります。選び直してください。" % value)
		for id: String in ids:
			options.add_item(id if clips.has(id) else id + "（ありません）")
			options.set_item_metadata(options.item_count - 1, id)
			if id == value:
				options.select(options.item_count - 1)
		editor._action_state(options, why, "部隊が止まっているときの動き" if key == "stand" else "部隊が歩いているときの動き")
	if not clips.is_empty():
		notes.append("部隊にしている間、「動作」の欄とキーは使いません。")
	var count := int(_value(troop, "count"))
	var columns := mini(int(_value(troop, "columns")), count)
	if int(_value(troop, "columns")) > count:
		notes.append("列の数が人数より多いので、%d列で並びます。" % count)
	if columns == 1:
		notes.append("列が1つなので、横の間隔は見た目に出ません。")
	if count <= columns:
		notes.append("全員が1段に並ぶので、縦の間隔は見た目に出ません。")
	var keys: Dictionary = track.get("keys", {})
	if keys.get("x", []).is_empty() and keys.get("y", []).is_empty():
		notes.append("X・Y のキーがないので、部隊は歩きません。動かすには X・Y のキーを打ってください。")
	if bool(_value(troop, "auto_face")) and not keys.get("facing", []).is_empty():
		notes.append("向きのキーがあるので、手前・奥はキーの向きを使います。左右は進む向きに合わせます。")
	(controls.note as Label).text = "\n".join(notes)
