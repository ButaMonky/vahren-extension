# 「スクリプト制御」の頭書き（--track@ などの、文の先頭の行）を読んで、設定項目の一覧にする（#2673 段階5a）。
# 画面の部品は持たない（static だけ）。cutscene_script_control.gd はここを使うので、こちらからは preload しない。
#
# 使う順：parse（文 → 項目の一覧）→ stored_of（保存した値から、選んでいる区切りの分を取る）→
# resolve（Lua に渡す vars・track_vars・old を作る）。accept は1つの値の型と範囲の確かめ（欄と実行の両方が使う）。
#
# 項目 item の形（要らない鍵は持たない）：
#   type：track・check・color・colorlist・file・folder・font・figure・select・text・string・value・param（欄なし）・
#         group・group_end・separator
#   name（変数名）・label（画面に出す名前）・labels（色の一覧の名前の並び）・default（無いときは変数を作らない）
#   min・max・step・zero（つまみ）・choices（[{label, value}]）・alpha・undefined・count・max_count・fixed（色）
#   open（まとまり）・hide（[{left, op, value}] か {always}）・legacy（旧形式の --track0:・--check0:。obj.track0 などになる）
# 読み結果は覚えて使い回すので、受け取った側は書き換えないこと。
extends RefCounted

# 設定項目の数の上限。
const ITEM_LIMIT := 128
# 色の一覧の色の数の上限。
const COLOR_LIMIT := 16
# 1項目の文字の上限（バイト）。
const TEXT_LIMIT := 65536
# --track で最小・最大が読めないときの範囲。
const TRACK_RANGE := 100000.0
# 値を持つ項目の種類（resolve が変数にする）。
const VALUE_TYPES := ["track", "check", "color", "colorlist", "file", "folder", "font", "figure", "select", "text",
	"string", "value", "param"]
const DIALOG_KINDS := {"chk": "check", "col": "color", "fig": "figure", "font": "font"}

static var _cache := {}
static var _patterns := {}


# 文を読む。selected は選んでいる区切りの名前（無い・見つからないときは最初の区切り）。
# 結果：{blocks: 区切りの名前（区切りの無い文は空）, block: 選んだ区切り, body: Lua で動かす文, items, information}
static func parse(source: String, selected := "") -> Dictionary:
	var key := [source, selected]
	if _cache.has(key):
		return _cache[key]
	if _cache.size() > 256:
		_cache.clear()
	var lines := source.trim_prefix("\ufeff").split("\n")
	var blocks := PackedStringArray()
	var block := ""
	var body := source.trim_prefix("\ufeff")
	var starts := _block_starts(lines)
	if not starts.is_empty():
		for start: Array in starts:
			if not blocks.has(start[0]):
				blocks.append(start[0])
		block = selected if blocks.has(selected) else blocks[0]
		# 同じ名前の区切りが2つ以上あるときは、最初のもの。
		for i in starts.size():
			if starts[i][0] == block:
				var first: int = int(starts[i][1]) + 1
				var last: int = int(starts[i + 1][1]) if i + 1 < starts.size() else lines.size()
				lines = lines.slice(first, last)
				body = "\n".join(lines)
				break
	var found := {"items": [], "places": {}, "hides": {}, "information": []}
	_read_header(found, lines)
	for item: Dictionary in found.items:
		var name := str(item.get("name", ""))
		if found.hides.has(name):
			item["hide"] = found.hides[name]
	var result := {"blocks": blocks, "block": block, "body": body, "items": found.items,
		"information": found.information}
	_cache[key] = result
	return result


# 保存した値（script_values）から、区切り block の置き場の写しを作る。block が "" なら直下の @ で始まらない値。
static func stored_of(script_values: Variant, block: String) -> Dictionary:
	var out := {}
	if not script_values is Dictionary:
		return out
	var place: Variant = script_values
	if not block.is_empty():
		place = script_values.get("@" + block)
	if not place is Dictionary:
		return out
	# 読む側の上限：手で作った巨大な値でも毎コマの写しが重くならないよう、
	# 鍵は 256 個まで、値は _small の範囲だけを使う（越えた値は既定値になる）。
	for key: Variant in place:
		if out.size() >= 256:
			break
		var name := str(key)
		var value: Variant = place[key]
		if name.begins_with("@") or value is Dictionary:
			continue
		if not _small(value, [4096]):
			continue
		out[name] = value.duplicate(true) if value is Array else value
	return out


# 値が小さいか。配列は 256 個まで、入れ子を合わせて要素 4096 個まで、文字は 64 KiB（UTF-8）まで。
static func _small(value: Variant, budget: Array) -> bool:
	budget[0] -= 1
	if budget[0] < 0:
		return false
	if value is String:
		return value.length() <= 65536 and value.to_utf8_buffer().size() <= 65536
	if value is Array:
		if value.size() > 256:
			return false
		for part: Variant in value:
			if not _small(part, budget):
				return false
	elif value is Dictionary:
		if value.size() > 256:
			return false
		for part: Variant in value.values():
			if not _small(part, budget):
				return false
	return true


# 読み結果と保存した値（stored_of の結果）から、Lua に渡す表を毎回新しく作る。
# 結果：{vars: 変数名→値, track_vars: --track@ の変数名→数, old: 旧形式の track0〜3・check0〜3}
static func resolve(parsed: Dictionary, stored: Dictionary) -> Dictionary:
	var vars := {}
	var track_vars := {}
	var old := {}
	for item: Dictionary in parsed.get("items", []):
		var type := str(item.type)
		if not VALUE_TYPES.has(type):
			continue
		var name := str(item.name)
		var has := item.has("default")
		var value: Variant = item.get("default")
		if type != "param" and stored.has(name):
			var read := accept(item, stored[name])
			if read.ok:
				value = read.value
				has = true
		# null は未指定の色。変数を作らない（Lua では nil）。
		if not has or value == null:
			continue
		if value is Dictionary or value is Array:
			value = value.duplicate(true)
		if item.has("legacy"):
			old[name] = value
		else:
			vars[name] = value
			if type == "track":
				track_vars[name] = value
	return {"vars": vars, "track_vars": track_vars, "old": old}


# 保存した値 value を、項目 item の型と範囲で確かめる。結果：{ok, value}。value は Lua に渡す型にそろえる。
static func accept(item: Dictionary, value: Variant) -> Dictionary:
	match str(item.get("type", "")):
		"track":
			if _is_number(value):
				return _ok(clampf(float(value), float(item.min), float(item.max)))
		"check":
			if value is bool or _is_number(value):
				var on: bool = value if value is bool else float(value) != 0.0
				if item.get("default") is bool:
					return _ok(on)
				return _ok(1 if on else 0)
		"color":
			if value == null:
				return _ok(null) if item.has("undefined") else _bad()
			if _is_color(value, item.has("alpha")):
				return _ok(int(value))
		"colorlist":
			if value is Array and not value.is_empty():
				return _ok(_color_list(item, value))
		"select":
			for choice: Dictionary in item.get("choices", []):
				if _same(value, choice.value):
					return _ok(choice.value)
		"file", "folder", "font", "figure", "text", "string":
			if value is String and value.to_utf8_buffer().size() <= TEXT_LIMIT:
				return _ok(value)
		"value":
			if value is String and value.to_utf8_buffer().size() <= TEXT_LIMIT:
				return read_literal(value)
	return _bad()


static func _ok(value: Variant) -> Dictionary:
	return {"ok": true, "value": value}


static func _bad() -> Dictionary:
	return {"ok": false, "value": null}


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _is_color(value: Variant, alpha: bool) -> bool:
	if not _is_number(value):
		return false
	var number := float(value)
	return number == floorf(number) and number >= 0.0 and number <= (4294967295.0 if alpha else 16777215.0)


static func _same(a: Variant, b: Variant) -> bool:
	if _is_number(a) and _is_number(b):
		return float(a) == float(b)
	return typeof(a) == typeof(b) and a == b


# 保存した色の並びを、個数（1〜最大数、fixed は最大数）にそろえ、位置を並べ直す。
# 足りない分は最後の色。色が読めない所は、同じ番目の既定の色。
static func _color_list(item: Dictionary, value: Array) -> Array:
	var count: int = int(item.max_count) if item.has("fixed") else clampi(value.size(), 1, int(item.max_count))
	var defaults: Array = item.get("default", [])
	var colors := []
	for i in count:
		var entry: Variant = value[mini(i, value.size() - 1)]
		var color: Variant = entry.get("col") if entry is Dictionary else null
		if color == null and entry is Dictionary and item.has("undefined"):
			colors.append(null)
		elif _is_color(color, item.has("alpha")):
			colors.append(int(color))
		elif not defaults.is_empty():
			colors.append(defaults[mini(i, defaults.size() - 1)].get("col"))
		else:
			colors.append(0)
	return _color_entries(colors)


# 色の並びを {col, pos} の並びにする。未指定（null）の色は col を持たない。位置は 0〜1 の等間隔。
static func _color_entries(colors: Array) -> Array:
	var out := []
	for i in colors.size():
		var entry := {"pos": float(i) / float(colors.size() - 1) if colors.size() > 1 else 0.0}
		if colors[i] != null:
			entry["col"] = colors[i]
		out.append(entry)
	return out


# ---- 区切り（@名前）と行 ----

static func _pattern(expression: String) -> RegEx:
	if not _patterns.has(expression):
		var pattern := RegEx.new()
		pattern.compile(expression)
		_patterns[expression] = pattern
	return _patterns[expression]


# 行ごとに、--[[ … ]] の複数行の注釈を飛ばした「読む行」を返す：[[行番号, 前後の空白を除いた行], …]。空の行は入れない。
static func _plain_lines(lines: PackedStringArray) -> Array:
	var out := []
	var close := ""
	for i in lines.size():
		var line := lines[i].strip_edges()
		if close.is_empty():
			var opened := _pattern("^--\\[(=*)\\[").search(line)
			if opened == null:
				if not line.is_empty():
					out.append([i, line])
				continue
			close = "]" + opened.get_string(1) + "]"
			line = line.substr(opened.get_end())
		var end := line.find(close)
		if end < 0:
			continue
		var rest := line.substr(end + close.length()).strip_edges()
		close = ""
		# 注釈を閉じた後ろに文があれば、そこは本体の行。
		if not rest.is_empty() and not rest.begins_with("--"):
			out.append([i, rest])
	return out


# 複数登録の文なら、区切りの [名前, 行番号] の並び。そうでなければ空。
static func _block_starts(lines: PackedStringArray) -> Array:
	var starts := []
	var first_code := true
	for entry: Array in _plain_lines(lines):
		var line: String = entry[1]
		if first_code and line.begins_with("--"):
			continue
		# 行の先頭の @ だけを区切りにする。
		var name := line.substr(1).strip_edges() if lines[entry[0]].begins_with("@") else ""
		if not name.is_empty():
			starts.append([name, entry[0]])
		elif first_code:
			return []
		first_code = false
	return starts


# 先頭から、-- で始まらない最初の行の手前までを読む。
static func _read_header(found: Dictionary, lines: PackedStringArray) -> void:
	var named := _pattern("^--([a-z]+)@([^:]*):(.*)$")
	var legacy := _pattern("^--(track|check)([0-3]):(.*)$")
	for entry: Array in _plain_lines(lines):
		var line: String = entry[1]
		if not line.begins_with("--"):
			return
		var match_named := named.search(line)
		if match_named != null:
			_read_named(found, match_named.get_string(1), match_named.get_string(2).strip_edges(), match_named.get_string(3))
			continue
		var match_old := legacy.search(line)
		if match_old != null:
			_read_legacy(found, match_old.get_string(1), int(match_old.get_string(2)), match_old.get_string(3))
			continue
		if line.begins_with("--hide@"):
			# 条件の無い --hide@名（: が無い形）。
			_read_hide(found, line.substr(7).strip_edges(), "")
		elif line.begins_with("--dialog:"):
			_read_dialog(found, line.substr(9))
		elif line.begins_with("--param:"):
			_read_param(found, line.substr(8))
		elif line.begins_with("--color:"):
			_add(found, _color_item("color", "色", line.substr(8).get_slice(",", 0), ""))
		elif line.begins_with("--file:"):
			_add(found, {"type": "file", "name": "file", "label": "ファイル", "default": ""})
		elif line.begins_with("--group:"):
			_add(found, _group_item("", line.substr(8)))
		elif line.strip_edges() == "--group":
			_add(found, {"type": "group_end"})
		elif line.begins_with("--separator:"):
			_add(found, {"type": "separator", "name": "", "label": _label(line.substr(12))})
		elif line.begins_with("--information:"):
			found.information.append(line.substr(14).strip_edges())


# 項目を並びに足す。同じ名前の値の項目は、後の行の内容に置き換える。
static func _add(found: Dictionary, item: Dictionary) -> void:
	var place := ""
	if VALUE_TYPES.has(item.type):
		place = ("old:" if item.has("legacy") else "new:") + str(item.name)
		if found.places.has(place):
			found.items[found.places[place]] = item
			return
	if found.items.size() >= ITEM_LIMIT:
		return
	if not place.is_empty():
		found.places[place] = found.items.size()
	found.items.append(item)


# 項目名。"yyy::xxx" は最後の :: より後ろ。
static func _label(text: String) -> String:
	var at := text.rfind("::")
	return (text.substr(at + 2) if at >= 0 else text).strip_edges()


static func _is_name(name: String) -> bool:
	return _pattern("^[A-Za-z_][A-Za-z0-9_]*$").search(name) != null


# --種類@名前:残り の1行。
static func _read_named(found: Dictionary, kind: String, name: String, rest: String) -> void:
	if not _is_name(name):
		return
	var comma := rest.find(",")
	var label := _label(rest.substr(0, comma) if comma >= 0 else rest)
	var after := rest.substr(comma + 1) if comma >= 0 else ""
	var parts := after.split(",")
	match kind:
		"track":
			_add(found, _track_item(name, label, parts))
		"check", "checksection":
			_add(found, _check_item(name, label, parts[0]))
		"color":
			_add(found, _color_item(name, label, parts[0], parts[1] if parts.size() > 1 else ""))
		"colorlist":
			_add(found, _color_list_item(name, rest.substr(0, comma) if comma >= 0 else rest, parts))
		"file", "folder":
			_add(found, {"type": kind, "name": name, "label": label, "default": ""})
		"font", "figure":
			_add(found, {"type": kind, "name": name, "label": label, "default": after.strip_edges()})
		"text", "string":
			_add(found, {"type": kind, "name": name, "label": label, "default": _text_default(after)})
		"select":
			_add(found, _select_item(name, rest))
		"value":
			var item := {"type": "value", "name": name, "label": label}
			var read := read_literal(after)
			if comma >= 0 and read.ok:
				item["default"] = read.value
			_add(found, item)
		"group":
			_add(found, _group_item(name, rest))
		"separator":
			_add(found, {"type": "separator", "name": name, "label": _label(rest)})
		"hide":
			_read_hide(found, name, rest)


static func _track_item(name: String, label: String, parts: PackedStringArray) -> Dictionary:
	var numbers := []
	var decimals := 0
	for i in 3:
		var text := parts[i].strip_edges() if i < parts.size() else ""
		var read := read_literal(text)
		if read.ok and _is_number(read.value):
			numbers.append(float(read.value))
			var dot := text.find(".")
			if dot >= 0:
				decimals = maxi(decimals, mini(text.length() - dot - 1, 9))
		else:
			numbers.append(null)
	var low: float = -TRACK_RANGE if numbers[0] == null else numbers[0]
	var high: float = TRACK_RANGE if numbers[1] == null else numbers[1]
	var step := pow(10.0, -decimals)
	if parts.size() > 3 and parts[3].strip_edges().is_valid_float() and float(parts[3].strip_edges()) > 0.0:
		step = float(parts[3].strip_edges())
	# 既定値は、範囲の外でも頭書きに書いたとおりにする（収めるのは保存した値だけ）。
	var item := {"type": "track", "name": name, "label": label, "min": minf(low, high), "max": maxf(low, high),
		"step": step, "default": 0.0 if numbers[2] == null else numbers[2]}
	if parts.size() > 4 and not parts[4].strip_edges().is_empty():
		item["zero"] = parts[4].strip_edges()
	return item


# --check の既定：true/false は真偽、数は整数の 0/1。
static func _check_item(name: String, label: String, text: String) -> Dictionary:
	var read := read_literal(text.strip_edges())
	var value: Variant = 0
	if read.ok and read.value is bool:
		value = read.value
	elif read.ok and _is_number(read.value):
		value = 1 if float(read.value) != 0.0 else 0
	return {"type": "check", "name": name, "label": label, "default": value}


static func _options(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for option: String in text.split("|"):
		out.append(option.strip_edges())
	return out


# 色の既定（0xRRGGBB か 10進数）。nil と undefined は未指定（null）。読めなければ 0。
static func _color_default(text: String) -> Variant:
	var word := text.strip_edges()
	if word == "nil" or word == "undefined":
		return null
	var read := read_literal(word)
	return int(read.value) if read.ok and _is_number(read.value) else 0


static func _color_item(name: String, label: String, text: String, options: String) -> Dictionary:
	var flags := _options(options)
	var item := {"type": "color", "name": name, "label": label, "default": _color_default(text)}
	if flags.has("alpha"):
		item["alpha"] = true
	if flags.has("undefined") or item.default == null:
		item["undefined"] = true
	return item


# --colorlist@名:項目名|項目名,色|色,最大数,オプション
static func _color_list_item(name: String, names: String, parts: PackedStringArray) -> Dictionary:
	var labels := []
	for text: String in names.split("|"):
		labels.append(_label(text))
	var colors := []
	for text: String in parts[0].split("|"):
		colors.append(_color_default(text))
	var most := colors.size()
	if parts.size() > 1 and parts[1].strip_edges().is_valid_int():
		most = parts[1].strip_edges().to_int()
	most = clampi(most, 1, COLOR_LIMIT)
	var flags := _options(parts[2] if parts.size() > 2 else "")
	var count := most if flags.has("fixed") else clampi(colors.size(), 1, most)
	var shown := []
	for i in count:
		shown.append(colors[mini(i, colors.size() - 1)])
	var item := {"type": "colorlist", "name": name, "label": labels[0], "labels": labels, "count": count,
		"max_count": most, "default": _color_entries(shown)}
	if flags.has("fixed"):
		item["fixed"] = true
	if flags.has("alpha"):
		item["alpha"] = true
	if flags.has("undefined") or shown.has(null):
		item["undefined"] = true
	return item


# 文字の既定。"…" で囲んだものは \n \t \" \\ を読み替え、そのままのものは \n だけを改行にする。
static func _text_default(text: String) -> String:
	var body := text.strip_edges()
	if body.length() < 2 or not body.begins_with("\"") or not body.ends_with("\""):
		return body.replace("\\n", "\n")
	body = body.substr(1, body.length() - 2)
	var escapes := {"n": "\n", "t": "\t", "\"": "\"", "\\": "\\"}
	var out := ""
	var i := 0
	while i < body.length():
		if body[i] == "\\" and i + 1 < body.length() and escapes.has(body[i + 1]):
			out += str(escapes[body[i + 1]])
			i += 2
		else:
			out += body[i]
			i += 1
	return out


# --select@名:項目名=既定,表示=値,…
static func _select_item(name: String, rest: String) -> Dictionary:
	var parts := rest.split(",")
	var equal := parts[0].find("=")
	var choices := []
	for i in range(1, parts.size()):
		var at := parts[i].rfind("=")
		if at < 0:
			continue
		var text := parts[i].substr(at + 1).strip_edges()
		var read := read_literal(text)
		choices.append({"label": parts[i].substr(0, at).strip_edges(), "value": read.value if read.ok else text})
	var value: Variant = 0 if choices.is_empty() else choices[0].value
	if equal >= 0:
		var text := parts[0].substr(equal + 1).strip_edges()
		var read := read_literal(text)
		value = read.value if read.ok else text
	return {"type": "select", "name": name, "label": _label(parts[0].substr(0, equal) if equal >= 0 else parts[0]),
		"choices": choices, "default": value}


# まとまり。rest は「名前,開くか」。
static func _group_item(name: String, rest: String) -> Dictionary:
	var comma := rest.rfind(",")
	var last := rest.substr(comma + 1).strip_edges() if comma >= 0 else ""
	var has_open := comma >= 0 and last in ["true", "false", "0", "1", ""]
	return {"type": "group", "name": name, "label": _label(rest.substr(0, comma) if has_open else rest),
		"open": not (has_open and last in ["false", "0"])}


# --hide@名:条件。読めない条件の行は無視する。
static func _read_hide(found: Dictionary, name: String, condition: String) -> void:
	if not _is_name(name):
		return
	var text := condition.strip_edges()
	var entry := {"always": true}
	if not text.is_empty():
		var read := _pattern("^([A-Za-z_][A-Za-z0-9_]*)\\s*(==|~=|>|<)\\s*(-?[0-9]+(\\.[0-9]+)?)$").search(text)
		if read == null:
			return
		entry = {"left": read.get_string(1), "op": read.get_string(2), "value": read.get_string(3).to_float()}
	if not found.hides.has(name):
		found.hides[name] = []
	found.hides[name].append(entry)


# 旧形式の --track0:項目名,最小,最大,既定,単位 と --check0:項目名,既定。
static func _read_legacy(found: Dictionary, kind: String, index: int, rest: String) -> void:
	var parts := rest.split(",")
	var name := "%s%d" % [kind, index]
	var label := _label(parts[0])
	var item: Dictionary
	if kind == "track":
		item = _track_item(name, label, parts.slice(1))
	else:
		item = _check_item(name, label, parts[1] if parts.size() > 1 else "0")
		item["default"] = float(item.default) != 0.0
	item["legacy"] = true
	_add(found, item)


# "a=1;b={1;2}" を、引用符と { } の外の ; で分ける。
# 引用符と { } は組ごとに最初の = より後ろ（値の側）だけで数える（項目名の ' などで区切りを失わない）。
static func _split_entries(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var from := 0
	var depth := 0
	var quote := ""
	var in_value := false
	var i := 0
	while i < text.length():
		var c := text[i]
		if not quote.is_empty():
			if c == "\\":
				i += 1
			elif c == quote:
				quote = ""
		elif not in_value:
			if c == "=":
				in_value = true
			elif c == ";":
				out.append(text.substr(from, i - from))
				from = i + 1
		elif c == "\"" or c == "'":
			quote = c
		elif c == "{":
			depth += 1
		elif c == "}":
			depth -= 1
		elif c == ";" and depth <= 0:
			out.append(text.substr(from, i - from))
			from = i + 1
			in_value = false
		i += 1
	out.append(text.substr(from))
	return out


# 「local 」を除いた変数名。名前に使えなければ空。
static func _variable(text: String) -> String:
	var name := text.strip_edges()
	if name.begins_with("local "):
		name = name.substr(6).strip_edges()
	return name if _is_name(name) else ""


# 旧形式の --dialog:項目名/種類,local 変数=既定;…
static func _read_dialog(found: Dictionary, rest: String) -> void:
	for entry: String in _split_entries(rest):
		var comma := entry.find(",")
		var equal := entry.find("=", comma + 1)
		if comma < 0 or equal < 0:
			continue
		var name := _variable(entry.substr(comma + 1, equal - comma - 1))
		if name.is_empty():
			continue
		var head := entry.substr(0, comma)
		var type := "value"
		var slash := head.rfind("/")
		if slash >= 0 and DIALOG_KINDS.has(head.substr(slash + 1).strip_edges()):
			type = DIALOG_KINDS[head.substr(slash + 1).strip_edges()]
			head = head.substr(0, slash)
		var label := _label(head)
		var text := entry.substr(equal + 1).strip_edges()
		var read := read_literal(text)
		match type:
			"check":
				_add(found, _check_item(name, label, text))
				# --dialog の /chk は、true/false と書いても整数の 0/1。
				if read.ok and read.value is bool:
					_add(found, _check_item(name, label, "1" if read.value else "0"))
			"color":
				_add(found, _color_item(name, label, text, ""))
			"figure", "font":
				_add(found, {"type": type, "name": name, "label": label,
					"default": read.value if read.ok and read.value is String else text})
			_:
				var item := {"type": "value", "name": name, "label": label}
				if read.ok:
					item["default"] = read.value
				_add(found, item)


# 旧形式の --param:変数=値;…（欄は作らない）。
static func _read_param(found: Dictionary, rest: String) -> void:
	for entry: String in _split_entries(rest):
		var equal := entry.find("=")
		if equal < 0:
			continue
		var name := _variable(entry.substr(0, equal))
		var read := read_literal(entry.substr(equal + 1))
		if not name.is_empty() and read.ok:
			_add(found, {"type": "param", "name": name, "default": read.value})


# ---- Lua の値の書き方を読む ----

# Lua の値の書き方（数・文字列・true/false・入れ子の { } の表）だけを読む小さな読み手。load で実行はしない。
# 結果：{ok, value}。表は Dictionary（並んだ値は 1 から始まる整数の鍵、名前つきは文字の鍵）。
static func read_literal(text: String) -> Dictionary:
	var cursor := [0]
	var value: Variant = _read_value(text, cursor, 0)
	if value is _Failure:
		return _bad()
	_skip_space(text, cursor)
	if cursor[0] != text.length():
		return _bad()
	return _ok(value)


# 読めなかったことを表す印。
class _Failure:
	pass


static func _skip_space(text: String, cursor: Array) -> void:
	while cursor[0] < text.length() and text[cursor[0]] in [" ", "\t", "\r", "\n"]:
		cursor[0] += 1


static func _read_value(text: String, cursor: Array, depth: int) -> Variant:
	if depth > 8:
		return _Failure.new()
	_skip_space(text, cursor)
	if cursor[0] >= text.length():
		return _Failure.new()
	var c: String = text[cursor[0]]
	if c == "{":
		cursor[0] += 1
		return _read_table(text, cursor, depth)
	if c == "\"" or c == "'":
		return _read_string(text, cursor)
	var start: int = cursor[0]
	while cursor[0] < text.length() and not text[cursor[0]] in [",", ";", "}", " ", "\t", "\r", "\n", "="]:
		cursor[0] += 1
	var word := text.substr(start, cursor[0] - start)
	if word == "true":
		return true
	if word == "false":
		return false
	var body := word.trim_prefix("-").trim_prefix("+")
	if body.begins_with("0x") or body.begins_with("0X"):
		if not body.substr(2).is_valid_hex_number():
			return _Failure.new()
		var big := body.hex_to_int()
		return -big if word.begins_with("-") else big
	if word.is_valid_int():
		return word.to_int()
	if word.is_valid_float():
		return word.to_float()
	return _Failure.new()


static func _read_string(text: String, cursor: Array) -> Variant:
	var quote: String = text[cursor[0]]
	cursor[0] += 1
	var out := ""
	while cursor[0] < text.length():
		var c: String = text[cursor[0]]
		cursor[0] += 1
		if c == quote:
			return out
		if c == "\\" and cursor[0] < text.length():
			var next: String = text[cursor[0]]
			cursor[0] += 1
			out += {"n": "\n", "t": "\t", "r": "\r"}.get(next, next)
		else:
			out += c
	return _Failure.new()


# 名前に使える文字（英数字と _）か。
static func _is_word_char(c: String) -> bool:
	return c == "_" or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9")


static func _read_table(text: String, cursor: Array, depth: int) -> Variant:
	var table := {}
	var position := 1
	while true:
		_skip_space(text, cursor)
		if cursor[0] >= text.length():
			return _Failure.new()
		if text[cursor[0]] == "}":
			cursor[0] += 1
			return table
		# 名前つき（名前 = 値）かどうかを先読みする。
		var named := ""
		var key_start: int = cursor[0]
		while cursor[0] < text.length() and _is_word_char(text[cursor[0]]):
			cursor[0] += 1
		var word := text.substr(key_start, cursor[0] - key_start)
		_skip_space(text, cursor)
		if word.is_valid_identifier() and cursor[0] < text.length() and text[cursor[0]] == "=" \
				and (cursor[0] + 1 >= text.length() or text[cursor[0] + 1] != "="):
			cursor[0] += 1
			named = word
		else:
			cursor[0] = key_start
		var value: Variant = _read_value(text, cursor, depth + 1)
		if value is _Failure:
			return value
		if named.is_empty():
			table[position] = value
			position += 1
		else:
			table[named] = value
		_skip_space(text, cursor)
		if cursor[0] < text.length() and text[cursor[0]] in [",", ";"]:
			cursor[0] += 1
	return _Failure.new()
