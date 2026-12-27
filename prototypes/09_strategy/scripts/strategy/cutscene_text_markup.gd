# テキストの物の本文の、AviUtl2 の制御文字（見た目を変える印）を読み、文字ごとの置き場所を決める。
# 印の読み取り（tag）は本文の読み方（cutscene_message.gd）が使い、外した印は marks として描く側へ渡る。
# 置き場所（layout）は描く側（cutscene_canvas.gd）が使う。書体は描く側が渡す（font_for）。
# 対応する印（説明書の書き方）：
#   <s大きさ,書体,スタイル,縁の大きさ>（+・-・* で相対）  <@書体,装飾>  <@+B> <@-B>  <$>（初期値に戻す）
#   <r速度>  <c秒>  <p X,Y,Z>（+・- で相対）  <gw字間> <gh行間>  <tw横> <th縦> <tr角度>  ルビ </>漢字<!>かな</>  <//コメント//>
# この作品では <p> だけの印はクリック待ちに使うので、座標の印は数を書いたときだけ読む（相対の基準に戻す <p> は無い）。
#   <&絵文字名>（作品のフォルダの fonts の絵。cutscene_text_emoji.gd）
# まだ描かない印：<$名前>（テキストのプリセットが無い）。読んで外すだけ。
# 縦書きの揃え（anchor 9〜17）では、文字を上から下へ、行を右から左の列に並べる（印の無い縦書きと同じ置き方）。
extends RefCounted

const Emoji := preload("cutscene_text_emoji.gd")

const SPAN_PREFIXES := ["gw", "gh", "tw", "th", "tr"]
# ルビの大きさの既定（親の文字の大きさに掛ける）。
const RUBY_SCALE := 0.5
# 文字の真ん中の高さ（文字の大きさに掛ける。基準線からの上向きの量）。回転・拡大の中心に使う。
const MIDDLE := 0.35


# index から始まる印を読む。印でなければ空。戻りは {name, length, value}。
static func tag(source: String, index: int) -> Dictionary:
	if index >= source.length() or source[index] != "<":
		return {}
	if source.substr(index, 3) == "<//":
		var finish := source.find("//>", index + 3)
		return {} if finish < 0 else {"name": "comment", "length": finish + 3 - index, "value": null}
	if source.substr(index, 3) == "</>":
		return {"name": "block", "length": 3, "value": null}
	var close := source.find(">", index + 1)
	if close < 0:
		return {}
	var inside := source.substr(index + 1, close - index - 1)
	if inside.is_empty() or inside.contains("<") or inside.contains("\n"):
		return {}
	var length := close - index + 1
	for prefix: String in SPAN_PREFIXES:
		if inside.begins_with(prefix):
			var rest := inside.substr(2)
			if rest.is_empty():
				return {"name": prefix, "length": length, "value": null}
			return {"name": prefix, "length": length, "value": rest} if rest.is_valid_float() else {}
	var rest := inside.substr(1)
	match inside[0]:
		"s":
			if rest.is_empty():
				return {"name": "s", "length": length, "value": null}
			var parts := rest.split(",")
			if parts.size() > 4 or not (parts[0].is_empty() or _amount(parts[0])):
				return {}
			if parts.size() >= 4 and not (parts[3].is_empty() or parts[3].is_valid_float()):
				return {}
			return {"name": "s", "length": length, "value": parts}
		"@":
			return {"name": "@", "length": length, "value": rest}
		"$":
			return {"name": "$", "length": length, "value": rest}
		"r":
			if rest.is_empty():
				return {"name": "r", "length": length, "value": null}
			return {"name": "r", "length": length, "value": maxf(rest.to_float(), 0.0)} if rest.is_valid_float() else {}
		"c":
			if rest.is_empty():
				return {"name": "c", "length": length, "value": null}
			if rest.begins_with("*") and rest.substr(1).is_valid_float():
				return {"name": "c", "length": length, "value": rest.substr(1)}
			return {"name": "c", "length": length, "value": maxf(rest.to_float(), 0.0)} if rest.is_valid_float() else {}
		"p":
			var parts := rest.split(",")
			if parts.size() > 3:
				return {}
			for part: String in parts:
				if not part.is_empty() and not part.is_valid_float():
					return {}
			return {"name": "p", "length": length, "value": parts}
		"&":
			return {"name": "&", "length": length, "value": rest} if not rest.is_empty() else {}
		"!":
			var expand := rest.ends_with("+")
			var number := rest.trim_suffix("+")
			if not number.is_empty() and not number.is_valid_float():
				return {}
			return {"name": "ruby", "length": length,
				"value": {"scale": number.to_float() if not number.is_empty() else RUBY_SCALE, "expand": expand}}
	return {}


# 「10」「+10」「-10」「*1.5」のような大きさの指定か。
static func _amount(text: String) -> bool:
	return text.is_valid_float() or (text.begins_with("*") and text.substr(1).is_valid_float())


# ふりがなの文字から印を外す（ふりがなの中の色や大きさの印は描かない）。
static func plain(text: String) -> String:
	var out := ""
	var index := 0
	while index < text.length():
		if text.substr(index, 2) == "<<":
			out += "<"
			index += 2
			continue
		if text[index] == "<":
			var close := text.find(">", index)
			if close > index:
				index = close + 1
				continue
		out += text[index]
		index += 1
	return out


# 新しい大きさ。current は今の大きさ、initial は初期値。
static func _size(text: String, current: float, initial: float) -> float:
	if text.is_empty():
		return initial
	if text.begins_with("*"):
		return maxf(1.0, current * text.substr(1).to_float())
	if text.begins_with("+") or text.begins_with("-"):
		return maxf(1.0, current + text.to_float())
	return maxf(1.0, text.to_float())


# スタイルの文字（B=太字 I=斜体 S=取り消し線）を state に入れる。
static func _styles(letters: String, state: Dictionary, on := true) -> void:
	for letter: String in letters.to_upper():
		match letter:
			"B":
				state.bold = on
			"I":
				state.italic = on
			"S":
				state.strike = on


# 印1つで state を変える。initial は物の設定の値（初期値）。
static func apply(mark: Dictionary, state: Dictionary, initial: Dictionary) -> void:
	var value: Variant = mark.get("value")
	match String(mark.name):
		"s":
			if value == null:
				for key: String in ["size", "family", "bold", "italic", "strike", "outline"]:
					state[key] = initial[key]
				return
			var parts: PackedStringArray = value
			state.size = _size(parts[0], float(state.size), float(initial.size))
			if parts.size() >= 2 and not parts[1].is_empty():
				state.family = parts[1]
			if parts.size() >= 3:
				state.bold = false
				state.italic = false
				state.strike = false
				_styles(parts[2], state)
			if parts.size() >= 4 and not parts[3].is_empty():
				state.outline = maxf(parts[3].to_float(), 0.0)
		"@":
			var text := String(value)
			if text.is_empty():
				for key: String in ["family", "decoration", "bold", "italic", "strike"]:
					state[key] = initial[key]
			elif text.begins_with("+") or text.begins_with("-"):
				_styles(text.substr(1), state, text.begins_with("+"))
			else:
				var parts := text.split(",")
				if not parts[0].is_empty():
					state.family = parts[0]
				if parts.size() >= 2 and not parts[1].is_empty():
					var digits := ""
					var letters := ""
					for letter: String in parts[1]:
						if letter.is_valid_int():
							digits += letter
						else:
							letters += letter
					if not digits.is_empty():
						state.decoration = clampi(digits.to_int(), 0, 6)
					state.bold = false
					state.italic = false
					state.strike = false
					_styles(letters, state)
		"$":
			# テキストのプリセットはまだ無い。名前の無い <$> だけ、印で変えた見た目を全部初期値に戻す。
			if String(value).is_empty():
				for key: String in initial:
					state[key] = initial[key]
		"gw":
			state.gw = float(initial.gw) if value == null else float(String(value))
		"gh":
			state.gh = float(initial.gh) if value == null else float(String(value))
		"tw":
			state.tw = 1.0 if value == null else float(String(value))
		"th":
			state.th = 1.0 if value == null else float(String(value))
		"tr":
			if value == null:
				state.tr = 0.0
			elif String(value).begins_with("+") or String(value).begins_with("-"):
				state.tr = float(state.tr) + float(String(value))
			else:
				state.tr = float(String(value))


# 本文 text（印を外した後）の文字を並べる。marks・colors は本文の位置つきの印と色の区間。
# base は物の設定：size, family, bold, italic, decoration, outline, gw（字間）, gh（行間の足し）, step（行の送り）,
#   anchor（揃え 0〜8、-1 は古い揃え）, align（古い揃え "left"/"center"）, width（折り返す幅、0 は折り返さない）, ink, edge。
# font_for(family, bold, italic) -> Font。戻りは {glyphs, rubies, lines}。座標は物の位置（x, y）からの差。
# glyph = {index（改行も数えた文字の番号）, order（描く文字だけの番号）, at, text, x, baseline, size, font, ink, edge,
#   decoration, outline, strike, tw, th, tr, advance}。
static func layout(text: String, marks: Array, colors: Array, base: Dictionary, font_for: Callable) -> Dictionary:
	var initial := {"size": float(base.size), "family": String(base.family), "bold": bool(base.bold), "italic": bool(base.italic),
		"strike": false, "decoration": int(base.decoration), "outline": float(base.outline), "gw": float(base.gw), "gh": 0.0,
		"tw": 1.0, "th": 1.0, "tr": 0.0}
	var state := initial.duplicate()
	var server := TextServerManager.get_primary_interface()
	var breaks := server.string_get_character_breaks(text, "ja")
	var glyphs: Array[Dictionary] = []
	var rubies: Array[Dictionary] = []
	var lines: Array[Dictionary] = [{"width": 0.0, "size": float(state.size), "gh": 0.0, "ruby": 0.0}]
	var pen := 0.0
	var lift := 0.0
	var fixed: Variant = null
	var block_from := 0
	var mark_at := 0
	var color_at := 0
	var ink: Color = base.ink
	var edge: Color = base.edge
	var start := 0
	var order := 0
	var width := float(base.get("width", 0.0))
	# 縦書きでは pen は列の上からの位置で、1文字ごとに「文字の大きさ＋字間」だけ下へ進む。行は列（右から左）。
	var vertical := int(base.get("anchor", -1)) >= 9
	# 印 <&名前> で次の文字の前に置く絵文字（絵のファイルの場所）。
	var pending: Array[String] = []
	for index in breaks.size() + 1:
		var finish: int = breaks[index] if index < breaks.size() else text.length()
		if index == breaks.size() and start >= text.length():
			finish = start
		# この文字の前にある印と色を、置いた順に掛ける。
		while mark_at < marks.size() and int(marks[mark_at].at) <= start:
			var mark: Dictionary = marks[mark_at]
			mark_at += 1
			match String(mark.name):
				"block":
					block_from = int(mark.at)
				"ruby":
					rubies.append({"from": block_from, "to": int(mark.at), "text": String(mark.text),
						"scale": float(mark.scale), "expand": bool(mark.expand)})
					block_from = int(mark.at)
				"p":
					# 数だけなら本文の左上からの位置（以後は行に揃えない）、+・- なら今の所からずらす。
					var parts: PackedStringArray = mark.value
					# pen は行の進む向き、lift はそれと直角の向き。座標は縦書きでも X=右、Y=下。
					var here := Vector2(lift, pen) if vertical else Vector2(pen, lift)
					var spot := here if fixed == null else fixed as Vector2
					var absolute := false
					for axis in mini(parts.size(), 2):
						var part := parts[axis]
						if part.is_empty():
							continue
						var amount := part.to_float()
						if part.begins_with("+") or part.begins_with("-"):
							spot[axis] = spot[axis] + amount
						else:
							spot[axis] = amount
							absolute = true
					if absolute or fixed != null:
						fixed = spot
					else:
						pen = spot.y if vertical else spot.x
						lift = spot.x if vertical else spot.y
				"&":
					var picture := Emoji.path_of(String(mark.value))
					if not picture.is_empty() and Emoji.aspect(picture) > 0.0:
						pending.append(picture)
				_:
					apply(mark, state, initial)
		while color_at < colors.size() and int(colors[color_at].at) <= start:
			var run: Dictionary = colors[color_at]
			color_at += 1
			ink = Color(run.color, base.ink.a) if run.color is Color else base.ink
			edge = Color(run.edge, base.edge.a) if run.edge is Color else base.edge
		# 絵文字は次の文字の前に、文字と同じ並べ方で置く（本文の終わりの絵文字も置く）。
		var units: Array[String] = pending.duplicate()
		var emojis := units.size()
		pending.clear()
		if finish > start:
			units.append(text.substr(start, finish - start))
		for unit_at in units.size():
			var piece := units[unit_at]
			var picture := piece if unit_at < emojis else ""
			if picture.is_empty() and piece == "\n":
				lines.append({"width": 0.0, "size": float(state.size), "gh": 0.0, "ruby": 0.0})
				pen = 0.0
				lift = 0.0
				fixed = null
				block_from = finish
				continue
			var font: Font = font_for.call(String(state.family), bool(state.bold), bool(state.italic))
			var pixels := maxi(1, roundi(float(state.size)))
			# 絵文字の幅は、文字の大きさを高さにしたときの絵の幅。
			var advance := (float(state.size) * Emoji.aspect(picture) if not picture.is_empty()
				else font.get_string_size(piece, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x) * float(state.tw)
			# 進む量：横書きは文字の幅、縦書きは文字の大きさ（縦の送り）。
			var forward := float(state.size) * float(state.th) if vertical else advance
			if fixed == null and width > 0.0 and pen > 0.0 and pen + forward > width:
				lines.append({"width": 0.0, "size": float(state.size), "gh": 0.0, "ruby": 0.0})
				pen = 0.0
				lift = 0.0
				block_from = start
			var line: Dictionary = lines.back()
			var glyph := {"index": index, "order": order, "at": start, "text": piece, "size": float(state.size), "pixels": pixels,
				"font": font, "ink": ink, "edge": edge, "decoration": int(state.decoration), "outline": float(state.outline),
				"strike": bool(state.strike), "tw": float(state.tw), "th": float(state.th), "tr": float(state.tr),
				"advance": advance, "line": lines.size() - 1}
			if vertical:
				glyph.forward = forward
			if fixed != null:
				# 座標の印で決めた所（行に揃えない）。続く文字は行の進む向き（縦書きは下）へ並べる。
				glyph.fixed = fixed
				var moved := forward + float(state.gw)
				fixed = fixed + (Vector2(0.0, moved) if vertical else Vector2(moved, 0.0))
			else:
				glyph.x = pen
				glyph.lift = lift
				pen += forward + float(state.gw)
				line.width = maxf(float(line.width), pen - float(state.gw))
				line.size = maxf(float(line.size), float(state.size))
			line.gh = float(state.gh)
			glyphs.append(glyph)
			if not picture.is_empty():
				# 絵文字は文字として数えない（表示の速さ・文字毎の動きは次の文字と一緒）。
				glyph.text = ""
				glyph.emoji = picture
			else:
				order += 1
		if finish <= start:
			break
		start = finish
	# 本文の終わりにある印（最後のルビなど）。
	while mark_at < marks.size():
		var mark: Dictionary = marks[mark_at]
		mark_at += 1
		if mark.name == "ruby":
			rubies.append({"from": block_from, "to": int(mark.at), "text": String(mark.text),
				"scale": float(mark.scale), "expand": bool(mark.expand)})
			block_from = int(mark.at)
		elif mark.name == "block":
			block_from = int(mark.at)
	# ルビで行を広げる指定（+）があれば、その行の上を空ける。
	for ruby: Dictionary in rubies:
		if not ruby.expand:
			continue
		for glyph: Dictionary in glyphs:
			if int(glyph.at) >= int(ruby.from) and int(glyph.at) < int(ruby.to):
				var line: Dictionary = lines[int(glyph.line)]
				line.ruby = maxf(float(line.ruby), float(glyph.size) * float(ruby.scale))
				break
	if vertical:
		_place_columns(lines, glyphs, base)
	else:
		_place_lines(lines, glyphs, base)
	return {"glyphs": glyphs, "rubies": rubies, "lines": lines}


# 縦書き：行を右から左の列に並べ、列の中で文字を上から下へ置く。揃えは印の無い縦書き（TextStyle.baseline）と同じ。
# anchor 9〜17：横の位置（右・中・左）が anchor/3、縦の揃え（上・中央・下）が anchor%3。
# 文字の x は文字の左端、baseline は基準線（文字の大きさの8割を上の余白として足す）。
static func _place_columns(lines: Array[Dictionary], glyphs: Array[Dictionary], base: Dictionary) -> void:
	var anchor := int(base.anchor)
	var along := (anchor % 3) * 0.5
	var across := floorf((anchor % 9) / 3.0) * 0.5
	var size := float(base.size)
	var step := float(base.step)
	var count := lines.size()
	# ルビで列を広げる指定（+）の分は、その列の右を空ける。揃えの端は動かさない。
	var rubies := 0.0
	for line: Dictionary in lines:
		rubies += float(line.ruby)
	var widened := -rubies * across
	for column in count:
		var line := lines[column]
		# 列の横の中心（物の位置からの差）。一列目が一番右。列の間は行の送りに行間を足す。
		var middle := (across - 1.0) * size + ((count - 1) * across - column) * step + size * 0.5
		widened += float(line.ruby)
		var gap := widened
		for earlier in column:
			gap += float(lines[earlier].gh)
		line.left = middle - gap
		line.top = -float(line.width) * along
		line.baseline = float(line.top)
	for glyph: Dictionary in glyphs:
		var line: Dictionary = lines[int(glyph.line)]
		if glyph.has("fixed"):
			var spot: Vector2 = glyph.fixed
			glyph.x = float(lines[0].left) - float(glyph.advance) * 0.5 + spot.x
			glyph.baseline = float(lines[0].top) + float(glyph.forward) * 0.8 + spot.y
		else:
			# 並べたときの x は列の上からの位置。文字を列の中心に置き、基準線は文字の高さの8割下。
			var down := float(glyph.x)
			glyph.x = float(line.left) - float(glyph.advance) * 0.5 + float(glyph.lift)
			glyph.baseline = float(line.top) + down + float(glyph.forward) * 0.8


# 行ごとの基準線と揃えを決め、文字の x と baseline を物の位置からの差にする。
static func _place_lines(lines: Array[Dictionary], glyphs: Array[Dictionary], base: Dictionary) -> void:
	var anchor := int(base.anchor)
	if anchor >= 9:
		anchor = anchor % 3 + 3
	var step := float(base.step)
	var size := float(base.size)
	var baseline := 0.0
	for i in lines.size():
		var line := lines[i]
		var tall := float(line.size)
		if i == 0:
			baseline = float(line.ruby) + (tall * 0.8 if anchor >= 0 else 0.0)
		else:
			# 大きい文字の行は、上の行の下へはみ出す分（2割）と自分の上の分（8割）だけ送りを広げる。
			var previous := lines[i - 1]
			baseline += step + (float(previous.size) - size) * 0.2 + (tall - size) * 0.8 + float(previous.gh) + float(line.ruby)
		line.baseline = baseline
	var bottom: float = float(lines.back().baseline) + float(lines.back().size) * 0.2
	var top := 0.0
	var along := 0.0
	if anchor < 0:
		along = 0.0 if base.align == "left" else 0.5
	else:
		along = (anchor % 3) * 0.5
		top = -bottom * floorf((anchor % 9) / 3.0) * 0.5
	for line: Dictionary in lines:
		line.left = -float(line.width) * along
		line.baseline = float(line.baseline) + top
	for glyph: Dictionary in glyphs:
		var line: Dictionary = lines[int(glyph.line)]
		if glyph.has("fixed"):
			# 座標の印の所は、本文の左上（揃えた後の一行目の左上）から数える。
			var spot: Vector2 = glyph.fixed
			glyph.x = float(lines[0].left) + spot.x
			glyph.baseline = float(lines[0].baseline) + spot.y
		else:
			glyph.x = float(line.left) + float(glyph.x)
			glyph.baseline = float(line.baseline) + float(glyph.lift)


# ふりがなの置き場所。owners はふりがなが付くまとまりの文字。戻りは {text, at（基準線の左端）} の並び。
# 横書きは対象の上の真ん中に横向き、縦書きは対象の右側の真ん中に上から下へ並べる。
static func ruby_places(ruby: Dictionary, owners: Array, font: Font, pixels: int) -> Array[Dictionary]:
	var upright: bool = owners[0].has("forward")
	var left := INF
	var right := -INF
	var top := INF
	var bottom := -INF
	for glyph: Dictionary in owners:
		var tall := float(glyph.forward) if upright else float(glyph.size)
		# 縦書きの横幅は、列の中心から文字の大きさの半分（細い文字でも列の外に置く）。
		var wide := float(glyph.size) * float(glyph.tw) if upright else float(glyph.advance)
		var from := float(glyph.x) + (float(glyph.advance) - wide) * 0.5
		left = minf(left, from)
		right = maxf(right, from + wide)
		top = minf(top, float(glyph.baseline) - tall * 0.8)
		bottom = maxf(bottom, float(glyph.baseline) + tall * 0.2)
	var text := String(ruby.text)
	var places: Array[Dictionary] = []
	if not upright:
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		places.append({"text": text, "at": Vector2((left + right - width) * 0.5, top - pixels * 0.15)})
		return places
	var stops := TextServerManager.get_primary_interface().string_get_character_breaks(text, "ja")
	if not text.is_empty() and (stops.is_empty() or stops[-1] != text.length()):
		stops.append(text.length())
	var y := (top + bottom - stops.size() * pixels) * 0.5
	var first := 0
	for last: int in stops:
		var piece := text.substr(first, last - first)
		var width := font.get_string_size(piece, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		places.append({"text": piece, "at": Vector2(right + (pixels - width) * 0.5, y + pixels * 0.8)})
		y += pixels
		first = last
	return places


# 文字の回転・拡大の中心（物の位置からの差）。
static func center(glyph: Dictionary) -> Vector2:
	return Vector2(float(glyph.x) + float(glyph.advance) * 0.5, float(glyph.baseline) - float(glyph.size) * MIDDLE)


# 本文に、見た目を変える印（色以外）があるか。あれば文字ごとに描く。
static func needs_glyphs(marks: Array) -> bool:
	for mark: Dictionary in marks:
		if mark.name == "&":
			if not Emoji.path_of(String(mark.value)).is_empty():
				return true
		elif mark.name != "comment":
			return true
	return false
