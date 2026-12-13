# 数値欄の計算式と参照式で使う、小さな計算機（#1563）。
# 入力された文字を GDScript として実行せず、許した記号と関数だけを自分で読む。
# 記号の意味は AviUtl2 の計算（Lua）に合わせる。
#   ^ はべき乗（右から先に計算。-2^2 は -(2^2)）
#   % は床方向の余り（-1 % 3 は 2）
#   / は常に小数の割り算
# 0 で割るなど、答えが数にならない式は失敗として扱う（呼び出し側で元の値を残す）。
extends RefCounted

# 数値欄で打てる文字。AviUtl2 の数値欄と同じく数字と記号だけ（静的解析からの推定）。
const FIELD_CHARS := "0123456789+-.*/%^() "
# 参照式で使える関数。先頭に @ を付けて呼ぶ（例 @max(X, 0)）。値は [最少の引数の数, 最多の引数の数]。
# Lua の math と同じ名前のものと、AviUtl2 独自の clamp。
const FUNCTIONS := {
	"abs": [1, 1], "ceil": [1, 1], "floor": [1, 1], "sqrt": [1, 1], "exp": [1, 1], "log": [1, 2],
	"sin": [1, 1], "cos": [1, 1], "tan": [1, 1], "asin": [1, 1], "acos": [1, 1], "atan": [1, 2],
	"min": [1, 64], "max": [1, 64], "fmod": [2, 2], "rad": [1, 1], "deg": [1, 1], "clamp": [3, 3],
}
# 引数なしで使える定数（@pi）。
const CONSTANTS := {"pi": PI}
# 長すぎる式は読まない（誤って貼り付けた長文で止まらないように）。
const MAX_LENGTH := 512
# 同じ式を毎コマ読み直さないよう、読んだ結果を覚えておく数。
const CACHE_LIMIT := 256

static var _cache := {}


# 数値欄に打った文字を数にする。{"ok": 成否, "value": 数, "error": 理由}。
# 記号や数字以外が入っている、式が途中で切れている、答えが数にならないときは ok が false。
static func number_field(text: String) -> Dictionary:
	var trimmed := text.strip_edges()
	for character in trimmed:
		# 数を文字にしたときの指数表記（1e-05）だけは通す。
		if not FIELD_CHARS.contains(character) and character not in ["e", "E"]:
			return _fail("数値欄では数字と + - * / % ^ ( ) だけが使えます。")
	return evaluate(trimmed)


# 式を計算する。名前（項目名など）は resolver(名前) で数に置き換える。
# resolver が無いとき、または null を返したときは「無効な項目」として失敗する。
static func evaluate(text: String, resolver := Callable()) -> Dictionary:
	var parsed := parse(text)
	if not parsed.ok:
		return parsed
	var state := {"error": ""}
	var value := _run(parsed.tree, resolver, state)
	if not state.error.is_empty():
		return _fail(state.error)
	if not is_finite(value):
		return _fail("計算の答えが数になりません（0 で割っていないか確かめてください）。")
	return {"ok": true, "value": value, "error": ""}


# 式の形だけを調べ、計算の木を返す。{"ok", "tree", "names", "error"}。
# names は式の中の名前の一覧（参照式の確認に使う）。
static func parse(text: String) -> Dictionary:
	if _cache.has(text):
		return _cache[text]
	var result := _parse(text)
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
	_cache[text] = result
	return result


static func _parse(text: String) -> Dictionary:
	if text.length() > MAX_LENGTH:
		return _fail("式が長すぎます（%d 文字まで）。" % MAX_LENGTH)
	var tokens := _tokens(text)
	if tokens.is_empty():
		return _fail("式が空です。")
	if tokens[0][0] == "error":
		return _fail(tokens[0][1])
	var reader := {"tokens": tokens, "at": 0, "error": "", "names": []}
	var tree: Variant = _additive(reader)
	if reader.error.is_empty() and reader.at < tokens.size():
		reader.error = "「%s」の位置で式が読めません。" % str(tokens[reader.at][1])
	if not reader.error.is_empty():
		return _fail(reader.error)
	return {"ok": true, "tree": tree, "names": reader.names, "error": ""}


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "value": 0.0, "tree": null, "names": [], "error": reason}


# 文字を「数」「名前」「関数」「記号」に分ける。読めない文字があれば ["error", 理由] だけを返す。
static func _tokens(text: String) -> Array:
	var tokens := []
	var i := 0
	while i < text.length():
		var c := text[i]
		if c in [" ", "\t", "\n", "\r", "　"]:
			i += 1
		elif c in ["+", "-", "*", "/", "%", "^", "(", ")", ","]:
			tokens.append(["op", c])
			i += 1
		elif c.is_valid_int() or (c == "." and i + 1 < text.length() and text[i + 1].is_valid_int()):
			var start := i
			while i < text.length() and (text[i].is_valid_int() or text[i] == "."):
				i += 1
			# 指数表記（1e5・2.5E-3）。e の後ろに数字が無ければ数の終わりとみなす。
			if i < text.length() and text[i] in ["e", "E"]:
				var after := i + 1
				if after < text.length() and text[after] in ["+", "-"]:
					after += 1
				if after < text.length() and text[after].is_valid_int():
					i = after
					while i < text.length() and text[i].is_valid_int():
						i += 1
			var number := text.substr(start, i - start)
			if not number.is_valid_float() or number.count(".") > 1:
				return [["error", "数「%s」が読めません。" % number]]
			tokens.append(["num", number.to_float()])
		elif c == "@":
			var start := i + 1
			i = start
			while i < text.length() and _name_char(text[i]) and text[i] != ".":
				i += 1
			var function := text.substr(start, i - start)
			if function.is_empty():
				return [["error", "@ の後ろに関数の名前を書いてください。"]]
			tokens.append(["fn", function])
		elif _name_char(c):
			var start := i
			while i < text.length() and _name_char(text[i]):
				i += 1
			tokens.append(["name", text.substr(start, i - start)])
		else:
			return [["error", "「%s」は式に使えません。" % c]]
	return tokens


# 名前に使える文字：記号・空白・@ 以外。$ と . も名前の一部（above.$、layer1.X）。
static func _name_char(c: String) -> bool:
	return c not in [" ", "\t", "\n", "\r", "　", "+", "-", "*", "/", "%", "^", "(", ")", ",", "@"]


static func _peek(reader: Dictionary) -> Array:
	return reader.tokens[reader.at] if reader.at < reader.tokens.size() else ["end", ""]


static func _take_op(reader: Dictionary, symbols: Array) -> String:
	var token := _peek(reader)
	if token[0] == "op" and token[1] in symbols:
		reader.at += 1
		return token[1]
	return ""


# 足し算・引き算（いちばん弱い）。
static func _additive(reader: Dictionary) -> Variant:
	var left: Variant = _multiplicative(reader)
	while reader.error.is_empty():
		var op := _take_op(reader, ["+", "-"])
		if op.is_empty():
			break
		left = ["bin", op, left, _multiplicative(reader)]
	return left


# 掛け算・割り算・余り。
static func _multiplicative(reader: Dictionary) -> Variant:
	var left: Variant = _unary(reader)
	while reader.error.is_empty():
		var op := _take_op(reader, ["*", "/", "%"])
		if op.is_empty():
			break
		left = ["bin", op, left, _unary(reader)]
	return left


# 符号。Lua と同じく ^ より弱い（-2^2 = -4）。+ は Lua には無いが、「+5」の表示をそのまま確定できるよう許す。
static func _unary(reader: Dictionary) -> Variant:
	var op := _take_op(reader, ["-", "+"])
	if op == "-":
		return ["neg", _unary(reader)]
	if op == "+":
		return _unary(reader)
	return _power(reader)


# べき乗。右から先に計算し、右側には符号を付けられる（2^-1）。
static func _power(reader: Dictionary) -> Variant:
	var base: Variant = _primary(reader)
	if reader.error.is_empty() and not _take_op(reader, ["^"]).is_empty():
		return ["bin", "^", base, _unary(reader)]
	return base


static func _primary(reader: Dictionary) -> Variant:
	if not reader.error.is_empty():
		return null
	var token := _peek(reader)
	reader.at += 1
	match token[0]:
		"num":
			return ["num", token[1]]
		"name":
			if not reader.names.has(token[1]):
				reader.names.append(token[1])
			return ["name", token[1]]
		"fn":
			return _call(reader, token[1])
		"op":
			if token[1] == "(":
				var inner: Variant = _additive(reader)
				if reader.error.is_empty() and _take_op(reader, [")"]).is_empty():
					reader.error = "括弧が閉じていません。"
				return inner
	reader.error = "式が途中で終わっています。" if token[0] == "end" else "「%s」の位置で式が読めません。" % str(token[1])
	return null


static func _call(reader: Dictionary, function: String) -> Variant:
	if CONSTANTS.has(function):
		return ["num", CONSTANTS[function]]
	if not FUNCTIONS.has(function):
		reader.error = "関数 @%s は使えません。" % function
		return null
	if _take_op(reader, ["("]).is_empty():
		reader.error = "@%s の後ろに ( ) で値を書いてください。" % function
		return null
	var arguments := []
	if _take_op(reader, [")"]).is_empty():
		while reader.error.is_empty():
			arguments.append(_additive(reader))
			if not _take_op(reader, [","]).is_empty():
				continue
			if _take_op(reader, [")"]).is_empty() and reader.error.is_empty():
				reader.error = "@%s の括弧が閉じていません。" % function
			break
	var limits: Array = FUNCTIONS[function]
	if reader.error.is_empty() and (arguments.size() < limits[0] or arguments.size() > limits[1]):
		reader.error = "@%s の値の数が合いません。" % function
	return ["call", function, arguments]


# 木を計算する。失敗の理由は state.error に入れる。
static func _run(node: Variant, resolver: Callable, state: Dictionary) -> float:
	if not state.error.is_empty() or not node is Array:
		return NAN
	match node[0]:
		"num":
			return float(node[1])
		"neg":
			return -_run(node[1], resolver, state)
		"name":
			var found: Variant = resolver.call(node[1]) if resolver.is_valid() else null
			if not (found is float or found is int):
				state.error = "無効な項目「%s」です。" % node[1]
				return NAN
			return float(found)
		"call":
			var values: Array[float] = []
			for argument: Variant in node[2]:
				values.append(_run(argument, resolver, state))
			return _function(node[1], values)
	var a := _run(node[2], resolver, state)
	var b := _run(node[3], resolver, state)
	match node[1]:
		"+": return a + b
		"-": return a - b
		"*": return a * b
		"/": return a / b if b != 0.0 else NAN
		"%": return a - floorf(a / b) * b if b != 0.0 else NAN
		"^": return pow(a, b)
	return NAN


static func _function(function: String, values: Array[float]) -> float:
	match function:
		"abs": return absf(values[0])
		"ceil": return ceilf(values[0])
		"floor": return floorf(values[0])
		"sqrt": return sqrt(values[0]) if values[0] >= 0.0 else NAN
		"exp": return exp(values[0])
		"log":
			if values.size() == 2:
				return log(values[0]) / log(values[1])
			return log(values[0])
		"sin": return sin(values[0])
		"cos": return cos(values[0])
		"tan": return tan(values[0])
		"asin": return asin(values[0])
		"acos": return acos(values[0])
		"atan": return atan2(values[0], values[1]) if values.size() == 2 else atan(values[0])
		"min":
			var low := values[0]
			for value in values:
				low = minf(low, value)
			return low
		"max":
			var high := values[0]
			for value in values:
				high = maxf(high, value)
			return high
		"fmod": return fmod(values[0], values[1]) if values[1] != 0.0 else NAN
		"rad": return deg_to_rad(values[0])
		"deg": return rad_to_deg(values[0])
		"clamp": return clampf(values[0], values[1], values[2])
	return NAN
