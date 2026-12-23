extends RefCounted
# #1173：台詞が出たとき、話し手の立ち絵の動きを1回だけ再生する。
# 集める計算と、テキストの設定欄の2つの欄を置く。

const Clock := preload("cutscene_clock.gd")
# 選んだ立ち絵は、動きが「なし」の間は作品に書かず、この編集画面だけで覚える。
const PICKS := &"line_motion_picks"


# 今出ている台詞の動きを、立ち絵の帯のIDごとに集める。後から出た台詞が勝つ。
# 秒数は台詞の声と同じ経過秒（クリック待ちの間も進む）。
static func collect(found: Dictionary, track: Dictionary, at: float, clock: Dictionary) -> void:
	var motion: Variant = track.get("line_motion")
	if not motion is Dictionary or String(motion.get("clip", "")).is_empty():
		return
	var portrait := String(motion.get("portrait", ""))
	var start := float(track.start)
	if found.has(portrait) and float(found[portrait].start) > start:
		return
	var seconds := maxf(0.0, at - start)
	if clock.has("e"):
		var elapsed := float(clock.e)
		# 本番で目印へ飛んだ後の e には飛ぶ前との差が入るので、先に取り除く。
		if clock.has("scene_time"):
			elapsed = Clock.elapsed_at(clock.stops, clock.waits, float(clock.scene_time))
		seconds = maxf(0.0, elapsed - Clock.BirthTimeline.new(clock).elapsed_on_arrival(start))
	found[portrait] = {"start": start, "value": {"clip": String(motion.clip), "seconds": seconds}}


static func problem(track: Dictionary) -> String:
	if not track.has("line_motion"):
		return ""
	var motion: Variant = track.line_motion
	if not motion is Dictionary or not motion.get("portrait") is String or not motion.get("clip") is String:
		return "話し手の動きの指定を確認してください。"
	return ""


# テキストの設定欄。editor はカットエディター。
static func add_settings(editor: Object, track: Dictionary) -> void:
	var fields: Control = editor._fields
	editor._label("動かす立ち絵")
	var portraits := OptionButton.new()
	portraits.name = &"TextLineMotionPortrait"
	fields.add_child(portraits)
	editor._label("話し手の動き")
	var clips := OptionButton.new()
	clips.name = &"TextLineMotionClip"
	fields.add_child(clips)
	var reason: Label = editor._label("")
	reason.name = &"TextLineMotionReason"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var note: Label = editor._label("骨に付けた粒子は、この動きには付いて行きません。")
	note.name = &"TextLineMotionNote"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var controls := {"editor": editor, "track": track, "portraits": portraits, "clips": clips, "reason": reason}
	portraits.item_selected.connect(_choose_portrait.bind(controls))
	clips.item_selected.connect(_choose_clip.bind(controls))
	var speaker := fields.get_node_or_null("TextSpeaker") as LineEdit
	if speaker != null:
		speaker.text_changed.connect(_speaker_changed.bind(controls))
	_refresh(controls)


static func _portrait_tracks(editor: Object) -> Array:
	return editor.shot.get("tracks", []).filter(func(other: Dictionary) -> bool: return other.kind == "portrait")


static func _picked(editor: Object, track: Dictionary) -> String:
	if track.has("line_motion"):
		return String(track.line_motion.get("portrait", ""))
	var picks: Dictionary = editor.get_meta(PICKS, {})
	# 覚えた帯がもう無いとき（別の場面の同じIDなど）は、話し手の名前から選び直す。
	if picks.has(track.id) and (String(picks[track.id]).is_empty() or _portrait_tracks(editor).any(
			func(other: Dictionary) -> bool: return other.id == picks[track.id])):
		return String(picks[track.id])
	var speaker := String(track.get("speaker", ""))
	if not speaker.is_empty():
		for other: Dictionary in _portrait_tracks(editor):
			if editor.track_title(other) == speaker:
				return other.id
	return ""


static func _remember(editor: Object, track: Dictionary, portrait: String) -> void:
	var picks: Dictionary = editor.get_meta(PICKS, {})
	picks[track.id] = portrait
	editor.set_meta(PICKS, picks)


static func _fill(button: OptionButton, items: Dictionary, value: String) -> void:
	button.clear()
	for id: String in items:
		button.add_item(items[id])
		button.set_item_metadata(button.item_count - 1, id)
		if id == value:
			button.select(button.item_count - 1)


static func _refresh(controls: Dictionary) -> void:
	var editor: Object = controls.editor
	var track: Dictionary = controls.track
	var portrait := _picked(editor, track)
	var clip := String(track.get("line_motion", {}).get("clip", ""))
	var names := {"": "（選んでください）"}
	var source := ""
	for other: Dictionary in _portrait_tracks(editor):
		names[other.id] = editor.track_title(other)
		if other.id == portrait:
			source = String(other.get("source", ""))
	var lost := not portrait.is_empty() and not names.has(portrait)
	if lost:
		names[portrait] = portrait + "（ありません）"
	var motions := {"": "なし"}
	if source.ends_with(".json"):
		for id: String in editor._canvas._rig(source).get("clips", {}):
			motions[id] = id
	var why := ""
	if names.size() == 1:
		why = "この場面に立ち絵がないので、話し手の動きは選べません。"
	elif lost:
		why = "動かす立ち絵が見つかりません。選び直してください。本番は動きなしで進みます。"
	elif portrait.is_empty():
		why = "先に「動かす立ち絵」を選ぶと、話し手の動きを選べます。"
	elif motions.size() == 1:
		why = "この立ち絵の素材には動きがないので、話し手の動きは選べません。"
	elif not clip.is_empty() and not motions.has(clip):
		why = "動き「%s」がありません。本番は動きなしで進みます。" % clip
	if not clip.is_empty() and not motions.has(clip):
		motions[clip] = clip + "（ありません）"
	_fill(controls.portraits, names, portrait)
	_fill(controls.clips, motions, clip)
	editor._action_state(controls.portraits, "" if names.size() > 1 else why, "話し手の動きを再生する立ち絵の帯")
	# 動きの指定が残っているときは、「なし」に戻せるように押せるままにする。
	editor._action_state(controls.clips, "" if motions.size() > 1 else why, "台詞が出たときに1回だけ再生する動き")
	var reason: Label = controls.reason
	reason.text = why
	reason.visible = not why.is_empty()


static func _speaker_changed(_value: String, controls: Dictionary) -> void:
	_refresh(controls)


static func _choose_portrait(index: int, controls: Dictionary) -> void:
	var editor: Object = controls.editor
	var track: Dictionary = controls.track
	var portrait := String(controls.portraits.get_item_metadata(index))
	_remember(editor, track, portrait)
	if track.has("line_motion"):
		var before: Dictionary = editor._edit_view()
		if portrait.is_empty():
			track.erase("line_motion")
		else:
			track.line_motion.portrait = portrait
		editor._changed("話し手の動きの立ち絵を変更", before)
	_refresh(controls)


static func _choose_clip(index: int, controls: Dictionary) -> void:
	var editor: Object = controls.editor
	var track: Dictionary = controls.track
	var clip := String(controls.clips.get_item_metadata(index))
	var portrait := _picked(editor, track)
	if clip == String(track.get("line_motion", {}).get("clip", "")):
		return
	var before: Dictionary = editor._edit_view()
	_remember(editor, track, portrait)
	if clip.is_empty():
		track.erase("line_motion")
	else:
		track.line_motion = {"portrait": portrait, "clip": clip}
	editor._changed("話し手の動きを変更", before)
	_refresh(controls)
