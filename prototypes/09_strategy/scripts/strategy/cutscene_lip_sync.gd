extends RefCounted
# 声の大きさから、立ち絵の口を開ける・閉じるキーを打つ（#1125）。打った後は普通のキー。

const Cuts := preload("cutscene_sample.gd")
const Message := preload("cutscene_message.gd")
const Waveform := preload("cutscene_waveform.gd")
const Canvas := preload("cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const TICKS := 30.0
const MIN_SECONDS := 0.06
const CLOSE_RATIO := 0.6
const TITLE := "声から口のキーを打つ"


# 戻り値は [[声の中の秒, 開いているか], …]。最初の声から始まり、最後は必ず閉じる。
static func spans(peaks: PackedFloat32Array, seconds: float, level: float, min_seconds := MIN_SECONDS) -> Array:
	var result: Array = []
	if peaks.is_empty() or seconds <= 0.0:
		return result
	var column := seconds / peaks.size()
	var raw: Array = []
	var opened := -1.0
	for i in peaks.size():
		if opened < 0.0:
			if peaks[i] >= level and peaks[i] > 0.0:
				opened = i * column
		elif peaks[i] < level * CLOSE_RATIO:
			raw.append([opened, i * column])
			opened = -1.0
	if opened >= 0.0:
		raw.append([opened, seconds])
	# 1/30秒の刻みにそろえてから、短い閉じをつなぎ、残った短い開きを消す。
	var shortest := maxi(1, ceili(min_seconds * TICKS - 0.000001))
	var merged: Array = []
	for pair: Array in raw:
		var from := roundi(float(pair[0]) * TICKS)
		var to := roundi(float(pair[1]) * TICKS)
		if not merged.is_empty() and from - int(merged[-1][1]) < shortest:
			merged[-1][1] = maxi(to, int(merged[-1][1]))
		else:
			merged.append([from, to])
	for pair: Array in merged:
		if int(pair[1]) - int(pair[0]) >= shortest:
			result.append([minf(pair[0] / TICKS, seconds), true])
			result.append([minf(pair[1] / TICKS, seconds), false])
	return result


# この場面の声の一覧。origin は場面の中の鳴り始め、base はそのときの声の中の秒。
static func voices(shot: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for track: Dictionary in shot.get("tracks", []):
		if not track.get("enabled", true):
			continue
		var voice := {"id": track.id, "origin": float(track.start), "end": float(track.end), "base": 0.0, "rate": 1.0,
			"speaker": "", "text": false}
		if track.kind == "text" and not String(track.get("voice", "")).is_empty():
			voice.source = String(track.voice)
			voice.speaker = String(track.get("speaker", ""))
			voice.text = true
			var body := String(track.get("properties", {}).get("text", "")).replace("\n", " ")
			voice.label = "台詞：%s「%s」" % [voice.speaker, body.left(20)]
		elif track.kind == "audio" and not track.has("clear_audio_buffer") and not String(track.get("source", "")).is_empty():
			voice.source = String(track.source)
			voice.base = Cuts._media_time(track, float(track.start))
			voice.label = "音声の帯：%s（%s）" % [track.get("name", track.id), voice.source.get_file()]
		elif track.kind == Cuts.FRAME_CLIP and Cuts.video_has_audio(track) \
				and not String(track.get("video", {}).get("sound", "")).is_empty():
			var video: Dictionary = track.video
			voice.source = String(video.sound)
			voice.rate = float(video.get("speed", 100.0)) / 100.0
			voice.base = float(video.get("position", 0.0)) + (float(track.start) - Cuts.key_origin(track)) * voice.rate
			voice.label = "動画の音：%s" % track.get("name", track.id)
		else:
			continue
		if voice.rate > 0.0:
			result.append(voice)
	return result


# クリックを待つ時刻（目印と本文の <p>）。
static func waits(shot: Dictionary) -> Array[float]:
	var result: Array[float] = []
	for marker: Dictionary in shot.get("markers", []):
		if marker.get("kind") == "stop":
			result.append(float(marker.time))
	for track: Dictionary in shot.get("tracks", []):
		if track.kind == "text" and track.get("enabled", true):
			for stop: Dictionary in Message.text_stops(track):
				result.append(float(stop.time))
	result.sort()
	return result


# 打つキーと置き換える範囲を作る。held は口のキーが無いときの口の形。
static func plan(portrait: Dictionary, voice: Dictionary, peaks: PackedFloat32Array, seconds: float, level: float,
		open_mouth: String, closed_mouth: String, stops: Array[float], held := "") -> Dictionary:
	var result := {"keys": [], "mouth": [], "removed": 0, "added": 0, "notes": PackedStringArray(), "problem": ""}
	if seconds * TICKS > Waveform.PEAK_LIMIT:
		result.notes.append("長い声なので、口の動きが粗くなります")
	var origin := float(voice.origin)
	var base := float(voice.base)
	var rate := float(voice.rate)
	var sound_end := origin + (seconds - base) / rate
	var voice_end := minf(float(voice.end), sound_end)
	var low := maxf(origin, float(portrait.start))
	var high := minf(voice_end, float(portrait.end))
	if high <= low:
		result.problem = "この声は、立ち絵の帯の時間と重なりません。"
		return result
	if voice.get("text", false) and sound_end > float(voice.end) + 0.001:
		result.notes.append("声が台詞の帯より長いので、帯の終わりまで打ちます")
	# キーを消す範囲は、待ちの後の声も含める。
	var replace_end := high
	for wait: float in stops:
		# 声の始まりと同じ時刻の待ちも数える（直前の台詞の終わりの待ちは 100万分の1秒だけ手前なので含まない）。
		if wait > origin - 0.0000001 and wait < voice_end - 0.000001:
			result.notes.append("クリック待ちより後の声には口が合いません")
			high = minf(high, wait - 1.0 / TICKS)
			break
	if high <= low:
		result.problem = "声の出だしでクリック待ちになるため、打てません（台詞の文字送りを設定するか、<p> を外すと打てます）。"
		return result
	var key_origin := Cuts.key_origin(portrait)
	var made: Array = []
	# 丸めで帯の外へ出ると保存できないので、帯の端に収める。
	var first_local := float(portrait.start) - key_origin
	var last_local := float(portrait.end) - key_origin
	var pairs := spans(peaks, seconds, level, MIN_SECONDS * rate)
	for i in range(0, pairs.size(), 2):
		var from := maxf(origin + (float(pairs[i][0]) - base) / rate, low)
		var to := minf(origin + (float(pairs[i + 1][0]) - base) / rate, high)
		if to - from >= MIN_SECONDS - 0.000001:
			made.append([clampf(snappedf(from - key_origin, 0.001), first_local, last_local), open_mouth, "step"])
			made.append([clampf(snappedf(to - key_origin, 0.001), first_local, last_local), closed_mouth, "step"])
	if made.is_empty():
		result.problem = "声とみなす大きさ以上の音が、打てる範囲にありません。"
		return result
	var kept: Array = []
	for key: Array in portrait.get("keys", {}).get("mouth", []):
		var at := float(key[0]) + key_origin
		# 範囲の終わりちょうどのキーは、次の台詞の出だしのことがあるので残し、そこには足さない。
		if absf(at - replace_end) <= 0.0005:
			kept.append(key.duplicate())
			made = made.filter(func(item: Array) -> bool: return absf(float(item[0]) - float(key[0])) > 0.0005)
		elif at >= low - 0.0005 and at < replace_end:
			result.removed += 1
		else:
			kept.append(key.duplicate())
	# 声の最初の無音で、前の開いた口が残らないようにする。
	var first := clampf(snappedf(low - key_origin, 0.001), first_local, last_local)
	if not made.is_empty() and float(made[0][0]) > first + 0.0005:
		var previous := Cuts.step_key(kept, first)
		if String(held if previous.is_empty() else previous[1]) != closed_mouth:
			made.push_front([first, closed_mouth, "step"])
	if made.is_empty():
		result.problem = "声とみなす大きさ以上の音が、打てる範囲にありません。"
		return result
	result.added = made.size()
	result.keys = made
	result.mouth = kept + made
	result.mouth.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return result


static func add_button(editor: Control, track: Dictionary) -> void:
	var button := Button.new()
	button.name = &"StoryLipSyncOpen"
	button.text = TITLE + "…"
	button.pressed.connect(open.bind(editor, track))
	editor._fields.add_child(button)
	editor._action_state(button, problem(editor, track), "声の大きさに合わせて、口を開ける・閉じるキーを並べます。")


# 打てない理由。打てるときは空。
static func problem(editor: Control, track: Dictionary) -> String:
	if track.get("locked", false) or not editor._can_edit_target(track):
		return "帯がロックされています。ロックを外してください。"
	var source := String(track.get("source", ""))
	if not source.ends_with(".json") or editor._canvas._rig(source).get("bones", []).is_empty():
		return "骨の無い絵には使えません。ボーン素材の立ち絵を選んでください。"
	if editor._canvas.mouth_options(source).size() < 2:
		return "口の素材がありません。素材に口の形を足してください。"
	if voices(editor.shot).is_empty():
		return "この場面に声がありません。台詞の声か、音声の帯を足してください。"
	return ""


static func open(editor: Control, track: Dictionary) -> void:
	if not problem(editor, track).is_empty():
		return
	editor.pause()
	var dialog := Dialog.new()
	dialog.setup(editor, track)
	editor.add_child(dialog)
	dialog.popup_centered()


static func apply(editor: Control, track: Dictionary, made: Dictionary) -> void:
	if not made.problem.is_empty() or not problem(editor, track).is_empty():
		return
	var before: Dictionary = editor._edit_view()
	var key_map: Dictionary = track.get("keys", {})
	key_map.mouth = made.mouth
	track.keys = key_map
	editor.selected_key = -1
	editor._key_selection.clear()
	editor._rebuild()
	editor._changed(TITLE, before)


class Dialog extends ConfirmationDialog:
	const Lip := preload("cutscene_lip_sync.gd")

	var editor: Control
	var track: Dictionary
	var list: Array[Dictionary]
	var wave: Waveform
	var made := {}
	var voice_picker := OptionButton.new()
	var open_picker := OptionButton.new()
	var closed_picker := OptionButton.new()
	var level := SpinBox.new()
	var info := Label.new()

	func setup(owner_editor: Control, portrait: Dictionary) -> void:
		editor = owner_editor
		track = portrait
		name = &"StoryLipSyncDialog"
		title = Lip.TITLE
		ok_button_text = "キーを打つ"
		cancel_button_text = "やめる"
		var grid := GridContainer.new()
		grid.columns = 2
		var body := VBoxContainer.new()
		body.custom_minimum_size = Vector2(620, 0)
		add_child(body)
		body.add_child(grid)
		list = Lip.voices(editor.shot)
		var portrait_name := String(track.get("name", track.get("title", track.id)))
		var chosen := -1
		for voice: Dictionary in list:
			voice_picker.add_item(voice.label)
			if chosen < 0 and voice.speaker == portrait_name:
				chosen = voice_picker.item_count - 1
		voice_picker.select(maxi(chosen, 0))
		var mouths: Dictionary = editor._canvas.mouth_options(track.source)
		for id: String in mouths:
			closed_picker.add_item("基本の口" if id.is_empty() else String(mouths[id]))
			closed_picker.set_item_metadata(closed_picker.item_count - 1, id)
			if not id.is_empty():
				open_picker.add_item(String(mouths[id]))
				open_picker.set_item_metadata(open_picker.item_count - 1, id)
		level.min_value = 1.0
		level.max_value = 100.0
		level.value = 10.0
		level.suffix = "%"
		for row: Array in [["声", voice_picker, "LipSyncVoice"], ["開いた口", open_picker, "LipSyncOpenMouth"],
				["閉じた口", closed_picker, "LipSyncClosedMouth"], ["声とみなす大きさ", level, "LipSyncLevel"]]:
			var label := Label.new()
			label.text = row[0]
			grid.add_child(label)
			row[1].name = row[2]
			row[1].size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(row[1])
		info.name = &"LipSyncInfo"
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size = Vector2(600, 90)
		body.add_child(info)
		voice_picker.item_selected.connect(_load)
		open_picker.item_selected.connect(_refresh)
		closed_picker.item_selected.connect(_refresh)
		level.value_changed.connect(_refresh)
		confirmed.connect(_confirm)
		visibility_changed.connect(_closed)
		_load(voice_picker.selected)

	func _load(index: int) -> void:
		var source := String(list[index].source)
		wave = Waveform.new(Rig.image_path(Canvas.SOURCE_BASE, source))
		_refresh(0)

	# 少しずつ読み、画面を止めない。
	func _process(_delta: float) -> void:
		if wave == null or wave.done:
			return
		var until := Time.get_ticks_usec() + 8000
		while not wave.done and Time.get_ticks_usec() < until:
			wave.advance()
			if wave.has_compressed_loader():
				break
		_refresh(0)

	func _refresh(_value: Variant) -> void:
		made = {}
		var reason := ""
		var lines := PackedStringArray()
		if not wave.done:
			var percent := 0 if wave.seconds <= 0.0 else int(wave.analyzed / wave.seconds * 100.0)
			reason = "波形を読んでいます… %d%%" % percent
		elif wave.peaks.is_empty():
			reason = wave.message
		else:
			var mouth := String(open_picker.get_selected_metadata())
			var closed := String(closed_picker.get_selected_metadata())
			made = Lip.plan(track, list[voice_picker.selected], wave.peaks, wave.seconds, level.value / 100.0,
				mouth, closed, Lip.waits(editor.shot), String(editor._base_value(track, "mouth", "")))
			reason = made.problem
			if mouth == closed:
				reason = "開いた口と閉じた口に、違う形を選んでください。"
			if reason.is_empty():
				lines.append("キーを %d 個打ちます。今ある口のキー %d 個を置き換えます" % [made.added, made.removed])
			lines.append_array(made.notes)
		if not reason.is_empty() and not lines.has(reason.trim_suffix("。")):
			lines.insert(0, reason)
		info.text = "\n".join(lines)
		get_ok_button().disabled = not reason.is_empty()
		get_ok_button().tooltip_text = reason

	func _confirm() -> void:
		level.apply()
		_refresh(0)
		if not get_ok_button().disabled:
			Lip.apply(editor, track, made)

	func _closed() -> void:
		if not visible:
			queue_free()
