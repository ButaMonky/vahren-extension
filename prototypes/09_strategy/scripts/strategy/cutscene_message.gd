# メッセージ窓の台詞と、表示・音声・クリック待ちが共有する時刻を決める。
extends RefCounted

const KIND := "message"
const DEFAULTS := {"x": 160.0, "y": 768.0, "width": 1600.0, "height": 240.0, "padding": 30.0,
	"reveal_speed": 30.0, "color": "#101828e8", "border_color": "#c8d4e0ff",
	"name_color": "#203048f0", "text_color": "#ffffffff", "radius": 12.0, "show_name": true,
	"image": "", "slice": 24.0}
const WAIT_TAG := "<w"
# #1108：台詞1行だけ窓の見た目を変えられる項目（大きさ・位置・文字送りは帯で共通）。
const LINE_STYLE_KEYS := ["color", "border_color", "name_color", "text_color", "image", "show_name"]


# 設定されていない項目だけ既定の窓から補う。
static func settings(track: Dictionary) -> Dictionary:
	return DEFAULTS.merged(track.get("properties", {}), true)


# 台詞の行に「この行だけの窓」があれば、帯の窓に重ねる。
static func line_settings(track: Dictionary, row: Dictionary) -> Dictionary:
	var own: Variant = row.get("style", {})
	return settings(track).merged(own, true) if own is Dictionary else settings(track)


static func _line_style_problem(row: Dictionary) -> String:
	var own: Variant = row.get("style", {})
	if not own is Dictionary:
		return "台詞「%s」の窓の見た目を確認してください。" % row.id
	for key: Variant in own:
		if key not in LINE_STYLE_KEYS or typeof(own[key]) != typeof(DEFAULTS[key]):
			return "台詞「%s」の窓の見た目「%s」を確認してください。" % [row.id, str(key)]
		if key != "image" and DEFAULTS[key] is String and not Color.html_is_valid(own[key]):
			return "台詞「%s」の窓の色「%s」を確認してください。" % [row.id, str(key)]
	return ""


# 時刻が前後したり、台詞を出し終わる前に次の行へ移ったりする設定を知らせる。
static func problem(track: Dictionary) -> String:
	var props: Variant = track.get("properties", {})
	if not props is Dictionary:
		return "メッセージ窓の設定を確認してください。"
	for key: Variant in props:
		if not DEFAULTS.has(key) or typeof(props[key]) != typeof(DEFAULTS[key]) \
				and not (DEFAULTS[key] is float and props[key] is int):
			return "メッセージ窓の設定「%s」を確認してください。" % str(key)
		if DEFAULTS[key] is float and not is_finite(float(props[key])):
			return "メッセージ窓の数値は有限の値で指定してください。"
		if key != "image" and DEFAULTS[key] is String and not Color.html_is_valid(props[key]):
			return "メッセージ窓の色「%s」を確認してください。" % str(key)
	var style := settings(track)
	if style.width < 160.0 or style.height < 100.0 or style.padding < 0.0 or style.padding * 2.0 >= style.width \
			or style.radius < 0.0 or style.radius > 64.0 or style.reveal_speed < 0.0 or style.reveal_speed > 120.0 \
			or style.slice < 0.0 or style.slice > 256.0 or style.padding * 2.0 >= style.height:
		return "メッセージ窓の大きさと文字送りを確認してください。"
	var lines: Variant = track.get("lines", [])
	if not lines is Array:
		return "メッセージ窓に台詞の一覧がありません。"
	var ids := {}
	var previous_at := -1.0
	var previous_end := 0.0
	var duration := float(track.end) - float(track.start)
	for row: Variant in lines:
		if not row is Dictionary or not row.get("id") is String or row.id.is_empty() or ids.has(row.id) \
				or not row.get("speaker", "") is String or not row.get("text") is String \
				or not row.get("voice", "") is String or row.get("wait", "click") not in ["click", "none"] \
				or not row.get("expressions", {}) is Dictionary:
			return "台詞の名前・本文・ID・声・表情・送り方を確認してください。"
		var own_style := _line_style_problem(row)
		if not own_style.is_empty():
			return own_style
		for target: Variant in row.get("expressions", {}):
			if not target is String or not row.expressions[target] is String:
				return "台詞から切り替える立ち絵と表情を確認してください。"
		var at: Variant = row.get("at")
		if not (at is float or at is int) or not is_finite(float(at)) or at < 0.0 or at >= duration \
				or at <= previous_at or float(at) < previous_end:
			return "台詞「%s」の時刻を確認してください。前の台詞の表示中には置けません。" % row.id
		ids[row.id] = true
		previous_at = float(at)
		previous_end = float(at) + reveal(row.text, float(style.reveal_speed)).duration
		if previous_end > duration:
			return "台詞「%s」が帯の終わりに収まりません。" % row.id
	return ""


# <w秒> は表示する文字から外し、その文字位置での待ちに置き換える。
static func reveal(source: String, speed: float, elapsed := INF) -> Dictionary:
	var index := 0
	var total := 0.0
	var visible := 0
	var parts := PackedStringArray()
	while index < source.length():
		var tag := source.find(WAIT_TAG, index)
		var stop := source.find(">", tag + WAIT_TAG.length()) if tag >= 0 else -1
		var delay := source.substr(tag + WAIT_TAG.length(), stop - tag - WAIT_TAG.length()) if stop >= 0 else ""
		var valid := delay.is_valid_float() and is_finite(delay.to_float()) and delay.to_float() >= 0.0
		var end := tag if valid else stop + 1 if stop >= 0 else source.length()
		var words := source.substr(index, end - index)
		parts.append(words)
		if speed > 0.0:
			visible += clampi(floori((elapsed - total) * speed + 0.000001), 0, words.length()) if is_finite(elapsed) else words.length()
			total += words.length() / speed
			if valid:
				total += delay.to_float()
		else:
			visible += words.length()
		index = stop + 1 if valid else end
	return {"text": "".join(parts), "duration": total, "visible": visible}


# 同じ開始時刻を基準に、現在の台詞の表示・音・立ち絵を選ぶ。
static func line_at(track: Dictionary, at: float) -> Dictionary:
	if at < float(track.start) or at >= float(track.end):
		return {}
	var lines: Array = track.get("lines", [])
	for index in range(lines.size() - 1, -1, -1):
		var row: Dictionary = lines[index]
		if at >= float(track.start) + float(row.at):
			return row
	return {}


# 待たない行は、文字送りの設定を遅くしても最後まで表示してから次の行を出す。
static func reveal_rate(track: Dictionary, row: Dictionary, speed_scale: float) -> float:
	var authored := float(settings(track).reveal_speed)
	var scaled := authored * speed_scale
	if scaled <= 0.0 or speed_scale >= 1.0 or row.get("wait", "click") != "none":
		return scaled
	var index: int = track.lines.find(row)
	var next_at := float(track.lines[index + 1].at) if index + 1 < track.lines.size() else float(track.end) - float(track.start)
	var revealed := reveal(row.text, authored)
	var count := String(revealed.text).length()
	var pauses := float(revealed.duration) - count / authored
	var available := next_at - float(row.at) - pauses
	if count == 0 or available <= 0.0:
		return scaled
	return maxf(scaled, count / (available - minf(0.05, available * 0.1)))


# 次の台詞と時刻が同じ場合も、クリック待ちの画面には前の台詞を残す。
static func stop_time(track: Dictionary, index: int, text_speed := 1.0) -> float:
	var row: Dictionary = track.lines[index]
	var onset := float(track.start) + float(row.at)
	var finish := onset + float(reveal(row.text, float(settings(track).reveal_speed) * text_speed).duration)
	var end := float(track.start) + float(track.lines[index + 1].at) if index + 1 < track.lines.size() else float(track.end)
	return minf(finish, end - minf(0.000001, (end - onset) * 0.5))


# @で話し手と表情を切り替え、続く各行に待ち・声・表示時刻を付ける。
static func parse_lines(script: String, portraits: Dictionary, first: float, speed: float) -> Dictionary:
	var rows: Array[Dictionary] = []
	var speaker := ""
	var expression := {}
	var at := first
	var serial := Time.get_ticks_usec()
	for raw: String in script.split("\n"):
		var line := raw.strip_edges()
		if line.is_empty():
			continue
		if line.begins_with("@"):
			var spec := line.substr(1).split(":", true, 1)
			speaker = spec[0].strip_edges()
			expression = {}
			if spec.size() == 2 and not spec[1].strip_edges().is_empty():
				var id: String = portraits.get(speaker, "")
				if id.is_empty():
					return {"problem": "「%s」の立ち絵を一つだけ置いてから表情を指定してください。" % speaker}
				expression[id] = spec[1].strip_edges()
			continue
		var wait := "none" if line.ends_with(" #nowait") else "click"
		if wait == "none":
			line = line.trim_suffix(" #nowait")
		var voice := ""
		var marker := line.find(" #voice=")
		if marker >= 0:
			voice = line.substr(marker + 8).strip_edges()
			line = line.left(marker).strip_edges()
		if line.is_empty():
			return {"problem": "台詞の本文を入力してください。"}
		var row := {"id": "paste-%d-%d" % [serial, rows.size()], "at": at, "speaker": speaker,
			"text": line, "voice": voice, "expressions": expression, "wait": wait}
		rows.append(row)
		at = next_time(row, speed)
	return {"problem": "台詞を1行以上入力してください。" if rows.is_empty() else "", "lines": rows}


# 台詞の声と表情を移しても、読み終わりから次の行までの間隔を保つ。
static func next_time(row: Dictionary, speed: float) -> float:
	return float(row.at) + maxf(0.2, float(reveal(row.text, speed).duration) + 0.2)
