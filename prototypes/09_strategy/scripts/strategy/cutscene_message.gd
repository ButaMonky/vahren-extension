# テキストの物の本文（<w秒>・<p>・<<・<#色>）の読み方と、<p> のクリック待ちの時刻を決める。
# 台詞の窓（message_window）と台詞のテキストは別の物。旧「メッセージ窓」の帯は②bで廃止した。
extends RefCounted

const Units := preload("cutscene_time_units.gd")
const ColorNames := preload("cutscene_color_names.gd")
const Markup := preload("cutscene_text_markup.gd")
const WAIT_TAG := "<w"
# 色の印：<#RRGGBB> は文字の色、<#RRGGBB,RRGGBB> は文字と縁取りの色、<#名前> は色の名前の表の色、<#> で元の色に戻す。
const COLOR_TAG := "<#"
const PAUSE_TAG := "<p>"
const ESCAPED_TAG := "<<"
const TEXT_PLAN_CACHE_LIMIT := 128
# 遊ぶ画面が「台詞」として履歴・既読に使う、1つのテキストの物の行の名前。
const LINE_ID := "text"
# まとめて入力で置く台詞の見た目（旧メッセージ窓の既定と同じ）。
const WINDOW_DEFAULTS := {"x": 160.0, "y": 768.0, "width": 1600.0, "height": 240.0, "radius": 12.0,
	"color": "#101828e8", "border_color": "#c8d4e0ff", "image": "", "slice": 24.0}
const LINE_DEFAULTS := {"x": 190.0, "y": 868.0, "line_width": 1540.0, "align": "left", "color": "#ffffffff",
	"outline_color": "#000000ff", "outline_size": 0.0, "reveal_speed": 30.0, "name_dy": -80.0,
	"name_plate_color": "#203048f0"}


static var _text_plans: Dictionary[String, Dictionary] = {}
# 作り置きを作ったときの色の名前の表の版。表が変わったら作り直す。
static var _plan_revision := -1


# テキストの物の本文：<w秒> は間、<p> はクリック待ち、<< は「<」そのもの、<#…> は色の印。
# AviUtl2 の制御文字（<s> <@> <$> <r> <c> <p座標> <gw> <gh> <tw> <th> <tr> <&> ルビ </>・<!> コメント <//…//>）も読む。
# 見た目を変える印は文字から外して marks に入れ、描く側（cutscene_text_markup.gd）が使う。
# 速度と待機の文字数は画面で一つに見える文字の数。描画側と同じ境界で数える。印は文字に数えない。
# colors は色の区間 [{at: 印を除いた本文での位置, color: 色か null（元の色）, edge: 縁取りの色か null}]。
# authored は作者が決めた表示速度。<r速度> の速さに、遊ぶ人の文字の速さの倍率（speed / authored）を掛ける。
# clears は <c> で文字を消す所 [{chars: そこまでの文字数, at: 本文での位置, time: 消す時刻}]。
static func reveal_text(source: String, speed: float, elapsed := INF, authored := 0.0) -> Dictionary:
	var text_plan := _text_plan(source)
	var factor := speed / authored if authored > 0.0 and speed > 0.0 else 1.0
	var total := 0.0
	var visible := 0
	var chars := 0
	var stops: Array[Dictionary] = []
	var clears: Array[Dictionary] = []
	for segment: Dictionary in text_plan.segments:
		var count: int = segment.count
		chars += count
		var rate: Variant = segment.get("rate")
		var pace := speed if rate == null else float(rate) * factor
		if pace > 0.0:
			visible += clampi(floori((elapsed - total) * pace + 0.000001), 0, count) if is_finite(elapsed) else count
			total += count / pace
		elif rate == null or not is_finite(elapsed) or elapsed + 0.000001 >= total:
			visible += count
		var each := float(segment.get("per_char", -1.0))
		total += float(segment.delay) if each < 0.0 else each * chars
		if segment.get("clear", false):
			clears.append({"chars": chars, "at": int(segment.end), "time": total})
		if segment.stop:
			stops.append({"index": stops.size(), "time": total, "chars": chars})
	return {"text": text_plan.text, "duration": total, "visible": visible, "stops": stops, "count": chars,
		"colors": text_plan.colors, "marks": text_plan.marks, "clears": clears}


# 文字ごとの出る時刻（秒、改行も数えた文字の番号の順）。reveal_text と同じ数え方。
static func char_times(source: String, speed: float, authored := 0.0) -> PackedFloat32Array:
	var text_plan := _text_plan(source)
	var factor := speed / authored if authored > 0.0 and speed > 0.0 else 1.0
	var times := PackedFloat32Array()
	var total := 0.0
	var chars := 0
	for segment: Dictionary in text_plan.segments:
		var count: int = segment.count
		var rate: Variant = segment.get("rate")
		var pace := speed if rate == null else float(rate) * factor
		for k in count:
			times.append(total + (k / pace if pace > 0.0 else 0.0))
		if pace > 0.0:
			total += count / pace
		chars += count
		var each := float(segment.get("per_char", -1.0))
		total += float(segment.delay) if each < 0.0 else each * chars
	return times


# 同じ本文を毎フレーム分解しない。タグを取り除いた本文全体から文字境界を取る。
static func _text_plan(source: String) -> Dictionary:
	if _plan_revision != ColorNames.revision:
		_text_plans.clear()
		_plan_revision = ColorNames.revision
	if _text_plans.has(source):
		return _text_plans[source]
	var segments: Array[Dictionary] = []
	# 読みかけの文字（words）・ここまでに区切った文字数（written）・区切った文字（parts）・<r> の速度（rate、null は作者の速度）。
	var st := {"words": "", "written": 0, "parts": [], "segments": segments, "rate": null}
	var index := 0
	var colors: Array[Dictionary] = []
	var marks: Array[Dictionary] = []
	var paint := {"color": null, "edge": null}
	while index < source.length():
		if source.substr(index, 2) == ESCAPED_TAG:
			st.words += "<"
			index += 2
		elif source.substr(index, 2) == COLOR_TAG and not color_tag(source, index).is_empty():
			var tag := color_tag(source, index)
			paint = {"color": tag.color, "edge": tag.edge if tag.has("edge") else paint.edge} if not tag.reset \
				else {"color": null, "edge": null}
			var at := int(st.written) + String(st.words).length()
			if not colors.is_empty() and int(colors[-1].at) == at:
				colors.pop_back()
			var previous: Dictionary = colors[-1] if not colors.is_empty() else {"color": null, "edge": null}
			if previous.color != paint.color or previous.edge != paint.edge:
				colors.append({"at": at, "color": paint.color, "edge": paint.edge})
			index += int(tag.length)
		elif source.substr(index, 3) == PAUSE_TAG:
			_cut(st, 0.0, true)
			index += 3
		elif source.substr(index, 2) == WAIT_TAG and is_finite(_wait_value(source, index)):
			var close := source.find(">", index + 2)
			var inside := source.substr(index + 2, close - index - 2)
			if inside.begins_with("*"):
				_cut(st, 0.0, false, {"per_char": inside.substr(1).to_float()})
			else:
				_cut(st, wait_seconds(inside), false)
			index = close + 1
		elif not Markup.tag(source, index).is_empty():
			var tag := Markup.tag(source, index)
			var at := int(st.written) + String(st.words).length()
			match String(tag.name):
				"comment":
					pass
				"r":
					_cut(st, 0.0, false)
					st.rate = tag.value
				"c":
					var wait: Variant = tag.value
					if wait is String:
						_cut(st, 0.0, false, {"per_char": String(wait).to_float(), "clear": true})
					else:
						_cut(st, float(wait) if wait != null else 0.0, false, {"clear": true})
					# 消す印の直後の改行は読まない（説明書どおり）。
					if source.substr(index + int(tag.length), 1) == "\n":
						index += 1
				"ruby":
					# <!…> の後から </> までが、前の文字のまとまりのふりがな（本文には入れない）。
					var finish := source.find("</>", index + int(tag.length))
					var reading := source.substr(index + int(tag.length), (finish if finish >= 0 else source.length()) - index - int(tag.length))
					var mark: Dictionary = tag.value.duplicate()
					mark.merge({"at": at, "name": "ruby", "text": Markup.plain(reading)}, true)
					marks.append(mark)
					index = finish if finish >= 0 else source.length()
					continue
				_:
					marks.append({"at": at, "name": tag.name, "value": tag.value})
			index += int(tag.length)
		else:
			st.words += source[index]
			index += 1
	_cut(st, 0.0, false)
	var text := "".join(PackedStringArray(st.parts))
	var boundaries := TextServerManager.get_primary_interface().string_get_character_breaks(text, "ja")
	var offset := 0
	var complete := 0
	for segment: Dictionary in segments:
		offset += int(segment.length)
		var previous := complete
		if boundaries.is_empty():
			complete = offset
		else:
			while complete < boundaries.size() and boundaries[complete] <= offset:
				complete += 1
		segment.count = complete - previous
	var plan := {"text": text, "segments": segments, "colors": colors, "marks": marks}
	if _text_plans.size() >= TEXT_PLAN_CACHE_LIMIT:
		_text_plans.erase(_text_plans.keys()[0])
	_text_plans[source] = plan
	return plan


# 読みかけの文字を一区切りにする。delay は区切りの後の待ち秒、stop はクリック待ち、extra は区切りに足す値。
static func _cut(st: Dictionary, delay: float, stop: bool, extra := {}) -> void:
	var words := String(st.words)
	st.written = int(st.written) + words.length()
	(st.parts as Array).append(words)
	var segment := {"length": words.length(), "delay": delay, "stop": stop, "rate": st.rate, "end": st.written}
	segment.merge(extra, true)
	(st.segments as Array).append(segment)
	st.words = ""


# index の <w…> の待ち秒（* 付きは文字数を掛ける数）。印でなければ NAN。
static func _wait_value(source: String, index: int) -> float:
	var close := source.find(">", index + 2)
	if close < 0:
		return NAN
	var inside := source.substr(index + 2, close - index - 2)
	if inside.begins_with("*"):
		var each := inside.substr(1)
		return each.to_float() if each.is_valid_float() and each.to_float() >= 0.0 else NAN
	var seconds := wait_seconds(inside)
	return seconds if is_finite(seconds) and seconds >= 0.0 else NAN


# index の位置から始まる色の印を読む。印でなければ（<#zz> や表に無い名前など）空を返し、文字のまま見せる。
# 戻りは {length: 印の文字数, reset: <#> か, color: 文字の色, edge: 縁取りの色（指定したときだけ）}。
static func color_tag(source: String, index: int) -> Dictionary:
	if source.substr(index, 2) != COLOR_TAG:
		return {}
	var close := source.find(">", index + 2)
	if close < 0:
		return {}
	var inside := source.substr(index + 2, close - index - 2)
	if inside.contains("<") or inside.contains("\n"):
		return {}
	var length := close - index + 1
	if inside.is_empty():
		return {"length": length, "reset": true}
	var parts := inside.split(",")
	if parts.size() > 2:
		return {}
	var ink: Variant = color_value(parts[0])
	if ink == null:
		return {}
	var tag := {"length": length, "reset": false, "color": ink}
	if parts.size() == 2:
		var edge: Variant = color_value(parts[1])
		if edge == null:
			return {}
		tag.edge = edge
	return tag


# 色の印の中の一つの色：6桁の16進数か、色の名前の表にある名前。読めなければ null。
static func color_value(text: String) -> Variant:
	var code: Variant = ColorNames.hex_color(text)
	return code if code != null else ColorNames.lookup(text)


# 1行分の文字（本文の first 文字目から）を、色の区間で切った描く単位にする。
# 戻りは [{from, to, ink, edge}]。from・to は行の中の位置。印の色は元の色の透明度を保つ。
static func color_segments(line: String, first: int, colors: Array, ink: Color, edge: Color) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var start := 0
	var now := [ink, edge]
	for run: Dictionary in colors:
		var at := int(run.at) - first
		if at >= line.length():
			break
		if at > start:
			result.append({"from": start, "to": at, "ink": now[0], "edge": now[1]})
			start = at
		now = [Color(run.color, ink.a) if run.color is Color else ink, Color(run.edge, edge.a) if run.edge is Color else edge]
	if start < line.length():
		result.append({"from": start, "to": line.length(), "ink": now[0], "edge": now[1]})
	return result


# <w> の中身：「0.3」は秒、「30f」は60フレーム/秒のフレーム数。読めなければ NAN。
static func wait_seconds(text: String) -> float:
	if text.ends_with("f"):
		var number := text.trim_suffix("f")
		return Units.from_frames(number.to_int()) if number.is_valid_int() and number.to_int() >= 0 else NAN
	return text.to_float() if text.is_valid_float() and is_finite(text.to_float()) else NAN


# 遊ぶ人の「文字の速さ」を掛け、遅くして終わりに間に合わないときは速める。
static func text_rate(track: Dictionary, body: String, authored: float, scale: float) -> float:
	var scaled := authored * scale
	if scaled <= 0.0 or scale >= 1.0:
		return scaled
	var revealed := reveal_text(body, authored)
	var count: int = revealed.count
	var pauses := float(revealed.duration) - count / authored
	var available := float(track.end) - float(track.start) - pauses
	if count == 0 or available <= 0.0:
		return scaled
	return maxf(scaled, count / (available - minf(0.05, available * 0.1)))


# 本文に本当の <p>（<< で打ち消されていないもの）があるか。
static func has_stop(body: String) -> bool:
	return body.contains(PAUSE_TAG) and reveal_text(body, 0.0).stops.size() > 0


# テキストの物の <p> ごとの待ち時刻。最後の <p> は物の終わりの直前までに収める（今の自動待ちと同じ規則）。
static func text_stops(track: Dictionary, text_speed := 1.0) -> Array:
	var props: Dictionary = track.get("properties", {})
	var body: Variant = props.get("text", "")
	if not body is String or not has_stop(body):
		return []
	var authored := float(props.get("reveal_speed", 0.0))
	var rate := text_rate(track, body, authored, text_speed)
	var onset := float(track.start)
	var end := float(track.end)
	var result: Array = []
	for stop: Dictionary in reveal_text(body, rate, INF, authored).stops:
		var time := onset + float(stop.time)
		result.append({"index": stop.index, "chars": stop.chars,
			"time": minf(time, end - minf(0.000001, (end - onset) * 0.5))})
	return result


# 文字の速さ 1.0 で <p> が物の終わり以降になる本文を知らせる。
static func text_problem(track: Dictionary) -> String:
	var props: Dictionary = track.get("properties", {})
	var body: Variant = props.get("text", "")
	if not body is String or not has_stop(body):
		return ""
	var rate := float(props.get("reveal_speed", 0.0))
	for stop: Dictionary in reveal_text(body, rate).stops:
		if float(track.start) + float(stop.time) >= float(track.end):
			return "本文の %d 個目の <p> が物の終わりまでに出し終わりません。物を長くするか文字送りを速くしてください。" % (int(stop.index) + 1)
	return ""


# 台詞として扱うテキストか（話し手・声・<p>・左揃えのどれかがある）。中央の字幕は台詞にしない。
static func is_dialogue(track: Dictionary) -> bool:
	if track.get("kind") != "text":
		return false
	var props: Dictionary = track.get("properties", {})
	return not String(track.get("speaker", "")).is_empty() or not String(track.get("voice", "")).is_empty() \
		or has_stop(String(props.get("text", ""))) or props.get("align", "center") == "left"


# @で話し手と表情を切り替え、続く各行を台詞の一覧にする。末尾の #voice=・#nowait を読む。
# portraits は立ち絵の名前→id。戻りは {problem, rows:[{speaker, text, voice, expressions, wait}]}。
static func parse_script(script: String, portraits: Dictionary) -> Dictionary:
	var rows: Array[Dictionary] = []
	var speaker := ""
	var expression := {}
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
					return {"problem": "「%s」の立ち絵を一つだけ置いてから表情を指定してください。" % speaker, "rows": []}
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
			return {"problem": "台詞の本文を入力してください。", "rows": []}
		rows.append({"speaker": speaker, "text": line, "voice": voice, "expressions": expression.duplicate(), "wait": wait})
	return {"problem": "台詞を1行以上入力してください。" if rows.is_empty() else "", "rows": rows}


# 台詞の本文を物の本文にする。「<」は <<、click なら最後に <p>（<w秒> と正しい色の印は残す）。
static func script_body(text: String, wait: String) -> String:
	var out := ""
	var index := 0
	while index < text.length():
		if text.substr(index, 2) == WAIT_TAG:
			var close := text.find(">", index + 2)
			var delay := text.substr(index + 2, close - index - 2) if close >= 0 else ""
			if close >= 0 and delay.is_valid_float() and is_finite(delay.to_float()) and delay.to_float() >= 0.0:
				out += text.substr(index, close - index + 1)
				index = close + 1
				continue
		var tag := color_tag(text, index)
		if not tag.is_empty():
			out += text.substr(index, int(tag.length))
			index += int(tag.length)
			continue
		out += "<<" if text[index] == "<" else text[index]
		index += 1
	return out + (PAUSE_TAG if wait == "click" else "")


# 読み終えて少し置くまでの長さ（秒）。次の台詞の始まりに使う。
static func read_length(body: String, speed: float) -> float:
	return maxf(0.2, float(reveal_text(body, speed).duration) + 0.2)
