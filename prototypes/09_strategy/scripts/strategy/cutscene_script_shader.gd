# 文の中の --[[shader@名前: 〜 ]] の区切りを読み、安全を確かめ、Godot のシェーダーの文字を組み立てる（#2673 段階6c）。
# 画面なしで動く。描くのは cutscene_script_render.gd。
# 6d：掛けてよいかの判断（設定・固まった記録・翻訳の数・1コマの合計・出力の大きさ）もここ（下の「掛ける判断」）。
#
# 守りの形：注釈を空白にした ASCII だけを読み、こちらの決まった文法（使える物の一覧）で全部を解き、
# Godot には「解いた語を空白でつないだ文字」だけを渡す。元の文字は渡さないので、検査と翻訳は食い違わない。
# 文法の外の物は、知らない物も含めて断る。
#
# 使う順：lookup(文, 名前) → 定義の確かめ結果（{"problem"} なら使わない）→ build(結果, sampler)・pack(結果["uniforms"], 定数)。
# Lua へ渡せるように、表の鍵は文字（String）で書く（result.key の形は使わない）。
extends RefCounted

# 区切り1つの大きさ（バイト）と、1つの文で使える区切りの数。
const SECTION_LIMIT := 16 * 1024
const SECTION_COUNT := 8
# 1画素の読み（texture・texelFetch）と、計算の重みの上限。texture・texelFetch の重みは 8。
const READ_LIMIT := 256
const WEIGHT_LIMIT := 8192
const READ_WEIGHT := 8
# 入れ子の繰り返しの回数の掛け算の上限。
const LOOP_LIMIT := 256
# 文の入れ子の深さの上限（読み手が再帰なので、深すぎる文で落ちないように）。
const DEPTH_LIMIT := 40
const SAMPLERS := ["clamp", "clip", "loop", "mirror", "dot"]
const CACHE_LIMIT := 128
# uniform の数の上限（多すぎる定数は、グラフィックボード側の翻訳で失敗しうる。こちらからは失敗が分からない）。
const UNIFORM_LIMIT := 64
# 出力の縦横、翻訳の数（1コマ・起動中）、1コマの合計（画素数×読み回数、画素数×計算の重み）の上限。
const OUTPUT_LIMIT := 4096
const COMPILE_PER_FRAME := 2
const COMPILE_LIMIT := 64
const FRAME_READ_LIMIT := 268435456
const FRAME_WEIGHT_LIMIT := 8589934592
# 「試し中」を消すまでの画面の更新の回数と、設定の鍵。
const TRIAL_FRAMES := 60
const SETTING_KEY := "work_shaders"

const UNIFORM_TYPES := {"float": 1, "vec2": 2, "vec3": 3, "vec4": 4}
const TYPES := ["void", "float", "int", "uint", "bool", "vec2", "vec3", "vec4", "ivec2", "ivec3", "ivec4",
	"uvec2", "uvec3", "uvec4", "bvec2", "bvec3", "bvec4", "mat2", "mat3", "mat4"]
# 呼べる計算の関数（書き戻す引数を持つ物は入れない）。
const FUNCTIONS := ["sin", "cos", "tan", "asin", "acos", "atan", "sinh", "cosh", "tanh", "asinh", "acosh", "atanh",
	"pow", "exp", "log", "exp2", "log2", "sqrt", "inversesqrt", "abs", "sign", "floor", "round", "roundEven",
	"trunc", "ceil", "fract", "mod", "min", "max", "clamp", "mix", "step", "smoothstep", "isnan", "isinf",
	"length", "distance", "dot", "cross", "normalize", "reflect", "refract", "faceforward", "matrixCompMult",
	"outerProduct", "transpose", "determinant", "inverse", "lessThan", "greaterThan", "lessThanEqual",
	"greaterThanEqual", "equal", "notEqual", "any", "all", "not", "radians", "degrees", "dFdx", "dFdy", "fwidth",
	"floatBitsToInt", "floatBitsToUint", "intBitsToFloat", "uintBitsToFloat"]
const SOURCES := ["src0", "src1", "src2", "src3"]
const CONSTANTS := ["PI", "TAU", "E"]
# どこにあっても断る語。
const FORBIDDEN := ["shader_type", "render_mode", "varying", "global", "instance", "group_uniforms", "stencil_mode",
	"struct", "while", "do", "switch", "case", "default", "TIME", "out", "inout", "discard"]
const FORBIDDEN_PREFIXES := ["sampler", "isampler", "usampler", "SCREEN_", "hint_", "ah_"]
# 名前として付けられない語（vertex などは Godot が別に呼ぶ関数になり、数えた量の外で動く）。
const RESERVED := ["vertex", "fragment", "light", "start", "process", "sky", "fog", "main", "target_size",
	"texture", "texelFetch", "textureSize", "uniform", "const", "in", "if", "else", "for", "return", "break",
	"continue", "true", "false"]
const ASSIGNS := ["=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>="]
# 2項の演算子と強さ（大きいほど先）。
const BINARY := {"||": 1, "&&": 2, "|": 3, "^": 4, "&": 5, "==": 6, "!=": 6, "<": 7, ">": 7, "<=": 7, ">=": 7,
	"<<": 8, ">>": 8, "+": 9, "-": 9, "*": 10, "/": 10, "%": 10}

static var _cache := {}
static var _read_cache := {}
static var _reported := {}
static var _token_pattern: RegEx

# 「試し中」と止める一覧の置き場（試験は別の場所へ替える）。
static var state_path := "user://cutscene_shader_state.cfg"
static var _loaded := false
static var _blocked := {}
# 今の起動で「試し中」の中身（ハッシュ → 記録した時の画面の更新の番号）。
static var _trials := {}
static var _tried := {}
# 翻訳できた物（ハッシュ|sampler → Shader）と、翻訳に失敗したハッシュ。
static var _shaders := {}
static var _broken := {}
static var _compiles := 0
static var _compile_frame := -1
static var _compiles_in_frame := 0
# 翻訳を次のコマに回した回数（canvas は、増えていたら次のコマで採時し直す）。
static var _deferred := 0
# 今文を動かしている描き手（canvas の番号：採時の順番）。同じ帯でも描き手が違えば別に数える。
static var scope := ""
# 今のコマの合計（呼び出しの鍵 → [読みの量, 重みの量]）。同じ物を同じコマで作り直しても二重に数えない。
static var _spent_frame := -1
static var _spent := {}
# 今動かしている文の本文・物の鍵・掛けると決めた呼び出し。
static var _body := ""
static var _object := ""
static var _frame_key := ""
static var _jobs: Array = []
static var _calls := 0
static var _random: Texture2D
static var _blank: Texture2D


# 文（複数登録なら選んでいる区切りの本文）から定義を取り出す。
# 結果：{"shaders": {名前: 中身}, "hlsl": {名前: ["pixelshader"・"computeshader"]}, "problems": [知らせる文]}
static func read(body: String) -> Dictionary:
	# 毎コマ呼ばれるので、本文ごとに覚える（受け取った側は書き換えないこと）。
	if _read_cache.has(body):
		return _read_cache[body]
	if _read_cache.size() >= CACHE_LIMIT:
		_read_cache.clear()
	var shaders := {}
	var hlsl := {}
	var problems := []
	var counted := 0
	for section: Array in _sections(body.replace("\r\n", "\n").replace("\r", "\n")):
		var kind: String = section[0]
		var name: String = section[1]
		var source: String = section[2]
		if kind != "shader":
			var kinds: Array = hlsl.get_or_add(name, [])
			if not kinds.has(kind):
				kinds.append(kind)
			continue
		if not _is_name(name):
			problems.append("shader@ の名前が使えません：" + name.left(64))
			continue
		# 同じ名前が2つ以上あるときは、最初のもの。
		if shaders.has(name):
			continue
		counted += 1
		if counted > SECTION_COUNT:
			problems.append("shader@ は1つの文で %d 個までです：%s" % [SECTION_COUNT, name])
			continue
		if source.to_utf8_buffer().size() > SECTION_LIMIT:
			problems.append("shader@%s が大きすぎます（16 KiB まで）" % name)
			shaders[name] = ""
			continue
		shaders[name] = source
	var result := {"shaders": shaders, "hlsl": hlsl, "problems": problems}
	_read_cache[body] = result
	return result


# 名前の定義を探して確かめる。結果は check と同じ。使えないときは
# {"problem": 理由, "kind": "name"・"missing"・"hlsl"・"rejected"}（hlsl は "hlsl" に区切りの種類も持つ）。
static func lookup(body: String, name: String) -> Dictionary:
	if name.contains("@"):
		return {"problem": "名前@スクリプト名 のシェーダーは使えません：" + name.left(64), "kind": "name"}
	var found := read(body)
	var shaders: Dictionary = found["shaders"]
	if shaders.has(name):
		var source: String = shaders[name]
		if source.is_empty():
			return {"problem": "shader@%s が空か大きすぎます" % name, "kind": "rejected"}
		return check(name, source)
	var hlsl: Dictionary = found["hlsl"]
	if hlsl.has(name):
		return {"problem": "「%s」は HLSL だけです。shader@ に書き直してください" % name.left(64), "kind": "hlsl",
			"hlsl": hlsl[name]}
	for problem: String in found["problems"]:
		if problem.ends_with("：" + name):
			return {"problem": problem, "kind": "rejected"}
	return {"problem": "シェーダーがありません：" + name.left(64), "kind": "missing"}


# 区切りの中身（name は入口の関数の名前）を確かめる。
# 通れば {"name", "uniforms": [{"name", "type", "size"}], "reads", "weight", "sources": [番号], "code", "hash"}。
# 断れば {"problem": 理由, "kind": "rejected"}。結果は覚えて使い回すので、受け取った側は書き換えないこと。
static func check(name: String, source: String) -> Dictionary:
	var key := [name, source]
	if _cache.has(key):
		return _cache[key]
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
	var result := _check(name, source)
	if result.has("problem"):
		result = {"problem": "shader@%s：%s" % [name.left(64), result["problem"]], "kind": "rejected"}
	_cache[key] = result
	return result


# 断った理由を Godot のログへ1回だけ出す（毎コマ呼ばれるため）。
static func report(text: String) -> void:
	if _reported.has(text) or _reported.size() > 256:
		return
	_reported[text] = true
	push_warning("[スクリプト制御] " + text)


# Lua の定数の並びを、uniform を書いた順に詰める。足りない分と数でない物は 0、余りは捨てる。
static func pack(uniforms: Array, constants: Array) -> Dictionary:
	var values := {}
	var at := 0
	for item: Dictionary in uniforms:
		var size: int = item["size"]
		var numbers := [0.0, 0.0, 0.0, 0.0]
		for i in size:
			if at < constants.size() and (constants[at] is float or constants[at] is int):
				var number := float(constants[at])
				numbers[i] = number if is_finite(number) else 0.0
			at += 1
		match size:
			1:
				values[item["name"]] = numbers[0]
			2:
				values[item["name"]] = Vector2(numbers[0], numbers[1])
			3:
				values[item["name"]] = Vector3(numbers[0], numbers[1], numbers[2])
			_:
				values[item["name"]] = Vector4(numbers[0], numbers[1], numbers[2], numbers[3])
	return values


# 確かめを通った結果から、Godot のシェーダーの文字を組み立てる。
# uniform の ah_ok は、翻訳できたかを uniform の一覧で確かめるための目印。
static func build(checked: Dictionary, sampler := "clamp") -> String:
	if not checked.has("code"):
		return ""
	var mode := sampler if SAMPLERS.has(sampler) else "clamp"
	var text := "shader_type canvas_item;\nrender_mode blend_disabled, unshaded;\n"
	text += "uniform float ah_ok;\nuniform vec2 target_size;\n"
	var filter := "filter_nearest" if mode == "dot" else "filter_linear"
	var repeat := "repeat_enable" if mode == "loop" else "repeat_disable"
	for index: int in checked["sources"]:
		text += "uniform sampler2D src%d : %s, %s;\n" % [index, filter, repeat]
		text += "vec4 ah_tex%d(vec2 uv) {\n" % index
		if mode == "clip":
			text += "if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) { return vec4(0.0); }\n"
		elif mode == "mirror":
			text += "uv = vec2(1.0) - abs(mod(uv, vec2(2.0)) - vec2(1.0));\n"
		text += "return texture(src%d, uv);\n}\n" % index
		# 絵の外の texelFetch は結果が決まらないので、端に寄せる（clip は透明）。
		text += "vec4 ah_fetch%d(ivec2 p, int lod) {\nivec2 last = textureSize(src%d, 0) - ivec2(1);\n" % [index, index]
		if mode == "clip":
			text += "if (p.x < 0 || p.y < 0 || p.x > last.x || p.y > last.y) { return vec4(0.0); }\n"
		text += "return texelFetch(src%d, clamp(p, ivec2(0), last), 0);\n}\n" % index
		text += "ivec2 ah_size%d(int lod) {\nreturn textureSize(src%d, 0);\n}\n" % [index, index]
	text += checked["code"]
	text += "void fragment() {\nCOLOR = %s(vec4(UV * target_size, 0.0, 1.0), UV);\n}\n" % checked["name"]
	return text


# ---- 掛ける判断（6d） ----
# 文を動かす前後に ScriptControl.run が呼ぶ。finish は、掛けると決めた呼び出しの並び（{"shader", "params"}）を返す。
static func begin(body: String, object_key: String, frame_key := "") -> void:
	_body = body
	_object = object_key
	_frame_key = frame_key
	_jobs = []
	_calls = 0


static func finish() -> Array:
	var jobs := _jobs
	_body = ""
	_object = ""
	_jobs = []
	return jobs


# 遊ぶ人の設定（作品の特殊な描画）。Bridge が無ければ入。
static func enabled() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var bridge: Node = tree.root.get_node_or_null("Bridge") if tree != null else null
	return bridge == null or bool(bridge.setting(SETTING_KEY, true))


# Lua の obj.pixelshader が呼ぶ。w・h は出力の大きさ、constants は数の並び。
# 掛けるなら 1 からの番号、掛けない（false を返す・素通し）なら 0。
static func request(name: String, sampler: String, constants: Variant, w: float, h: float) -> int:
	if not enabled():
		return 0
	var checked := lookup(_body, name)
	if checked.has("problem"):
		_refuse(str(checked["problem"]))
		return 0
	if w < 1.0 or h < 1.0 or w > OUTPUT_LIMIT or h > OUTPUT_LIMIT:
		_refuse("shader@%s の出力は縦横 %d までです" % [name, OUTPUT_LIMIT])
		return 0
	var shader := _shader_of(checked, sampler if SAMPLERS.has(sampler) else "clamp")
	if shader == null or not _spend(int(w) * int(h), int(checked["reads"]), int(checked["weight"])):
		return 0
	var given := []
	if constants is Array:
		given = constants
	elif constants is Dictionary:
		for i in range(1, constants.size() + 1):
			given.append(constants.get(i, constants.get(float(i))))
	_jobs.append({"shader": shader, "params": pack(checked["uniforms"], given)})
	return _jobs.size()


# 掛けない理由を、物ごとに1回出す。
static func _refuse(text: String) -> void:
	report("%s（%s）" % [text, _object.get_slice("#", 0)] if not _object.is_empty() else text)


# 翻訳した Shader。止めた中身・翻訳の失敗・翻訳の数の上限は null。
static func _shader_of(checked: Dictionary, sampler: String) -> Shader:
	var hash_of: String = checked["hash"]
	_load_state()
	if _blocked.has(hash_of):
		_refuse("shader@%s は、前に固まった（または落ちた）ので止めています。設定の「作品の特殊な描画」を切→入にすると戻ります" % checked["name"])
		return null
	if _broken.has(hash_of):
		return null
	var key := hash_of + "|" + sampler
	if _shaders.has(key):
		return _shaders[key]
	var frame := Engine.get_process_frames()
	if frame != _compile_frame:
		_compile_frame = frame
		_compiles_in_frame = 0
	if _compiles >= COMPILE_LIMIT:
		_refuse("新しいシェーダーの翻訳は起動中 %d 個までです" % COMPILE_LIMIT)
		return null
	# 残りは次のコマ。
	if _compiles_in_frame >= COMPILE_PER_FRAME:
		_deferred += 1
		return null
	_compiles += 1
	_compiles_in_frame += 1
	_start_trial(hash_of)
	var shader := compile(build(checked, sampler))
	if shader == null:
		_broken[hash_of] = true
		_end_trial(hash_of)
		_refuse("shader@%s を翻訳できません（型の間違いなど）" % checked["name"])
		return null
	_shaders[key] = shader
	return shader


static func deferred_count() -> int:
	return _deferred


# Godot に翻訳させる。失敗すると uniform の一覧が空になるので、目印の ah_ok で確かめる。
static func compile(code: String) -> Shader:
	var shader := Shader.new()
	shader.code = code
	for item: Dictionary in shader.get_shader_uniform_list():
		if str(item.get("name")) == "ah_ok":
			return shader
	return null


# 同じ画面で採り直す時、その画面の前の採時の分を合計から外す（描くのは最後の採時だけなので）。
static func forget(canvas_id: int) -> void:
	var head := "%d:" % canvas_id
	for key: String in _spent.keys():
		if key.begins_with(head):
			_spent.erase(key)


# 1コマの合計に足せれば true。
static func _spend(pixels: int, reads: int, weight: int) -> bool:
	var frame := Engine.get_process_frames()
	if frame != _spent_frame:
		_spent_frame = frame
		_spent = {}
	_calls += 1
	# 鍵の時刻（frame_key の「|」の前）も残すので、残像のように別の時刻で描く分は別に数える。
	var key := "%s/%s/%s/%d" % [scope, _frame_key, _object, _calls] if not _object.is_empty() else "/%d" % _spent.size()
	var read_total := pixels * maxi(reads, 1)
	var weight_total := pixels * maxi(weight, 1)
	for other: String in _spent:
		if other != key:
			read_total += int(_spent[other][0])
			weight_total += int(_spent[other][1])
	if read_total > FRAME_READ_LIMIT or weight_total > FRAME_WEIGHT_LIMIT:
		_refuse("1コマのシェーダーの量の上限を超えたので、残りは掛けません")
		return false
	_spent[key] = [pixels * maxi(reads, 1), pixels * maxi(weight, 1)]
	return true


# ---- 固まった後の自動停止 ----
# 起動して最初に使う時：前の起動の「試し中」が残っていれば、固まった・落ちたとみなして止める一覧へ移す。
static func _load_state() -> void:
	if _loaded:
		return
	_loaded = true
	_blocked = {}
	var file := ConfigFile.new()
	if file.load(state_path) != OK:
		return
	for item: Variant in file.get_value("shader", "blocked", []):
		_blocked[str(item)] = true
	var left: Variant = file.get_value("shader", "trial", [])
	for item: Variant in left:
		_blocked[str(item)] = true
	if not (left as Array).is_empty():
		_save_state()


static func _save_state() -> void:
	var file := ConfigFile.new()
	file.set_value("shader", "blocked", _blocked.keys())
	file.set_value("shader", "trial", _trials.keys())
	file.save(state_path)


static func _start_trial(hash_of: String) -> void:
	if _tried.has(hash_of):
		return
	_tried[hash_of] = true
	_trials[hash_of] = Engine.get_process_frames()
	_save_state()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and not tree.process_frame.is_connected(_tick):
		tree.process_frame.connect(_tick)


static func _end_trial(hash_of: String) -> void:
	if _trials.erase(hash_of):
		_save_state()


# 画面の更新ごと：使い始めて TRIAL_FRAMES 回が過ぎた物を「試し中」から消す（描くのをやめても数える）。
static func _tick() -> void:
	var now := Engine.get_process_frames()
	var changed := false
	for hash_of: String in _trials.keys():
		if now - int(_trials[hash_of]) >= TRIAL_FRAMES:
			_trials.erase(hash_of)
			changed = true
	if changed:
		_save_state()
	if _trials.is_empty():
		(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_tick)


# 止める一覧を空にする（設定を切→入にした時）。
static func reset_blocked() -> void:
	_load_state()
	_blocked = {}
	_save_state()


# アプリが普通に終わる時（bridge.gd）：「試し中」を消し、GPU の物を手放す。
static func on_exit() -> void:
	if not _trials.is_empty():
		_trials = {}
		_save_state()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.process_frame.is_connected(_tick):
		tree.process_frame.disconnect(_tick)
	_jobs = []
	_shaders = {}
	_random = null
	_blank = null


# 起動し直した形にする（試験用。ファイルは消さない）。
static func restart() -> void:
	_trials = {}
	on_exit()
	_tried = {}
	_broken = {}
	_blocked = {}
	_loaded = false
	_compiles = 0
	_compile_frame = -1
	_spent_frame = -1


# 今の起動で翻訳した数と、止めている中身の数（試験用）。
static func counts() -> Dictionary:
	_load_state()
	return {"compiles": _compiles, "blocked": _blocked.size(), "trials": _trials.size()}


# ---- resource の絵 ----
# "random"：256×256 の乱数の絵（r だけ。毎回同じ中身）。
static func random_texture() -> Texture2D:
	if _random == null:
		var numbers := RandomNumberGenerator.new()
		numbers.seed = 2673
		var image := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		for y in 256:
			for x in 256:
				image.set_pixel(x, y, Color8(numbers.randi_range(0, 255), 0, 0, 255))
		_random = ImageTexture.create_from_image(image)
	return _random


# resource を渡していない src に入れる透明の絵（何も入れないと Godot は白にする）。
static func blank_texture() -> Texture2D:
	if _blank == null:
		_blank = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	return _blank


# ---- 区切りを取り出す ----

# Lua の文字列と注釈を飛ばしながら、--[[種類@名前: の区切りを集める。結果は [種類, 名前, 中身] の並び。
static func _sections(text: String) -> Array:
	var found := []
	var at := 0
	var length := text.length()
	while at < length:
		var c := text[at]
		if c == "-" and text.substr(at, 2) == "--":
			var level := _long_level(text, at + 2)
			if level < 0:
				var end := text.find("\n", at)
				at = length if end < 0 else end + 1
				continue
			var from := at + 4 + level
			var close := text.find("]" + "=".repeat(level) + "]", from)
			if level == 0:
				_add_section(found, text.substr(from, (close if close >= 0 else length) - from), close >= 0)
			at = length if close < 0 else close + 2 + level
		elif c == "\"" or c == "'":
			at += 1
			while at < length and text[at] != c and text[at] != "\n":
				at += 2 if text[at] == "\\" else 1
			at += 1
		elif c == "[" and _long_level(text, at) >= 0:
			var level := _long_level(text, at)
			var close := text.find("]" + "=".repeat(level) + "]", at + 2 + level)
			at = length if close < 0 else close + 2 + level
		else:
			at += 1
	return found


# at から [=*[ が始まっていれば = の数、そうでなければ -1。
static func _long_level(text: String, at: int) -> int:
	if at >= text.length() or text[at] != "[":
		return -1
	var end := at + 1
	while end < text.length() and text[end] == "=":
		end += 1
	return end - at - 1 if end < text.length() and text[end] == "[" else -1


static func _add_section(found: Array, inside: String, closed: bool) -> void:
	for kind: String in ["shader", "pixelshader", "computeshader"]:
		if not inside.begins_with(kind + "@"):
			continue
		var colon := inside.find(":")
		var line_end := inside.find("\n")
		if colon < 0 or (line_end >= 0 and colon > line_end):
			return
		var name := inside.substr(kind.length() + 1, colon - kind.length() - 1).strip_edges()
		# 閉じていない区切りは中身を使わない（Lua でも書き方の誤り）。
		found.append([kind, name, inside.substr(colon + 1) if closed else ""])
		return


static func _is_name(name: String) -> bool:
	return name.length() <= 64 and name.is_valid_ascii_identifier()


# ---- 確かめ ----

static func _check(name: String, source: String) -> Dictionary:
	if source.to_utf8_buffer().size() > SECTION_LIMIT:
		return {"problem": "大きすぎます（16 KiB まで）"}
	var clean := _strip_comments(source.replace("\r\n", "\n").replace("\r", "\n"))
	if clean.has("problem"):
		return clean
	var tokens := _tokenize(clean["text"])
	if tokens.has("problem"):
		return tokens
	var reader := Reader.new(tokens["tokens"])
	return reader.read_unit(name)


# 注釈（//、/* */）を空白にする。残りは ASCII の表示できる文字・タブ・改行だけを許す。
static func _strip_comments(source: String) -> Dictionary:
	var out := PackedStringArray()
	var at := 0
	var length := source.length()
	var from := 0
	while at < length:
		var pair := source.substr(at, 2)
		if pair == "//":
			out.append(source.substr(from, at - from))
			out.append(" ")
			var end := source.find("\n", at)
			at = length if end < 0 else end
			from = at
		elif pair == "/*":
			out.append(source.substr(from, at - from))
			out.append(" ")
			var end := source.find("*/", at + 2)
			if end < 0:
				return {"problem": "閉じていない /* があります"}
			at = end + 2
			from = at
		else:
			at += 1
	out.append(source.substr(from))
	var text := "".join(out)
	for i in text.length():
		var code := text.unicode_at(i)
		if code != 9 and code != 10 and (code < 32 or code > 126):
			return {"problem": "注釈の外に ASCII でない文字があります"}
	return {"text": text}


static func _tokenize(text: String) -> Dictionary:
	if _token_pattern == null:
		_token_pattern = RegEx.create_from_string("\\G(?:" \
			+ "(?<space>[ \\t\\n]+)" \
			+ "|(?<word>[A-Za-z_][A-Za-z0-9_]*)" \
			+ "|(?<number>(?:0[xX][0-9a-fA-F]+u?" \
			+ "|(?:[0-9]+\\.[0-9]*|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?f?" \
			+ "|[0-9]+[eE][+-]?[0-9]+f?|(?:0|[1-9][0-9]*)u?)(?![A-Za-z0-9_.]))" \
			+ "|(?<punct><<=|>>=|\\+\\+|--|==|!=|<=|>=|&&|\\|\\||<<|>>|\\+=|-=|\\*=|/=|%=|&=|\\|=|\\^=" \
			+ "|[-+*/%<>=!~&|^(){};,.?:])" \
			+ ")")
	var tokens := PackedStringArray()
	var at := 0
	while at < text.length():
		var found := _token_pattern.search(text, at)
		if found == null or found.get_start() != at:
			return {"problem": "使えない文字か数の書き方があります：" + text.substr(at, 12).get_slice("\n", 0)}
		at = found.get_end()
		if not found.get_string("space").is_empty():
			continue
		var token := found.get_string()
		if not found.get_string("word").is_empty():
			if FORBIDDEN.has(token):
				return {"problem": token + " は使えません"}
			for prefix: String in FORBIDDEN_PREFIXES:
				if token.begins_with(prefix):
					return {"problem": token + " は使えません"}
		tokens.append(token)
	return {"tokens": tokens}


# 語の並びを文法どおりに読み、名前・回数・重みを確かめる。
# 最初の誤りで _problem を入れて語の終わりへ飛ぶので、どの繰り返しもそこで止まる。
class Reader extends RefCounted:
	const S := preload("cutscene_script_shader.gd")

	var _tokens: PackedStringArray
	# Godot に渡す語（texture などはここで内部の関数へ置き換える）。
	var _emit: PackedStringArray
	var _at := 0
	var _problem := ""
	var _depth := 0
	# 名前 → {"reads", "weight"}（手伝いの関数）。
	var _functions := {}
	var _globals := {}
	var _scopes: Array[Dictionary] = []
	var _loop_names := {}
	var _sources := {}
	var _entry := false
	# 今の場所の繰り返しの回数の掛け算と、読んでいる関数の読み・重みの合計。
	var _times := 1
	var _reads := 0
	var _weight := 0

	func _init(tokens: PackedStringArray) -> void:
		_tokens = tokens
		_emit = tokens.duplicate()

	func read_unit(entry_name: String) -> Dictionary:
		var uniforms := []
		var entry_done := false
		while _problem.is_empty() and _at < _tokens.size():
			if entry_done:
				_fail("入口の関数より後ろには何も書けません（手伝いの関数は入口より前）")
			elif _peek() == "uniform":
				_next()
				var type := _next()
				if not S.UNIFORM_TYPES.has(type):
					_fail("uniform は float・vec2・vec3・vec4 の「uniform 型 名前;」だけです")
					break
				var name := _new_name()
				_expect(";")
				_globals[name] = true
				uniforms.append({"name": name, "type": type, "size": S.UNIFORM_TYPES[type]})
				if uniforms.size() > S.UNIFORM_LIMIT:
					_fail("uniform は %d 個までです" % S.UNIFORM_LIMIT)
			else:
				entry_done = _function(entry_name)
		if _problem.is_empty() and not entry_done:
			_fail("入口の関数 vec4 %s(vec4 pos, vec2 uv) がありません" % entry_name)
		if _problem.is_empty() and _reads > S.READ_LIMIT:
			_fail("1画素の読みが %d 回を超えます" % S.READ_LIMIT)
		if _problem.is_empty() and _weight > S.WEIGHT_LIMIT:
			_fail("計算の重みが %d を超えます（%d）" % [S.WEIGHT_LIMIT, _weight])
		if not _problem.is_empty():
			return {"problem": _problem}
		var code := PackedStringArray()
		for token: String in _emit:
			if token.is_empty():
				continue
			code.append(token)
			code.append("\n" if token in [";", "{", "}"] else " ")
		var text := "".join(code)
		var sources := _sources.keys()
		sources.sort()
		return {"name": entry_name, "uniforms": uniforms, "reads": _reads, "weight": _weight, "sources": sources,
			"code": text, "hash": (entry_name + "\n" + text).sha256_text()}

	# 関数を1つ読む。入口なら true。
	func _function(entry_name: String) -> bool:
		var type := _next()
		if not S.TYPES.has(type):
			_fail("関数の外に書けるのは uniform と関数だけです：" + type)
			return false
		var name := _new_name()
		_entry = name == entry_name
		_reads = 0
		_weight = 0
		_scopes = [{}]
		_loop_names = {}
		_expect("(")
		var params := []
		while _problem.is_empty() and _peek() != ")":
			if not params.is_empty():
				_expect(",")
			if _peek() == "const":
				_next()
			if _peek() == "in":
				_next()
			var param := _next()
			if not S.TYPES.has(param) or param == "void":
				_fail("引数の型が使えません：" + param)
				break
			params.append(param)
			_declare(_new_name())
		_expect(")")
		if _entry and (type != "vec4" or params != ["vec4", "vec2"]):
			_fail("入口は vec4 %s(vec4 pos, vec2 uv) の形にしてください" % entry_name)
		if _peek() != "{":
			_fail("関数の { がありません")
		_block()
		# 自分の中から呼べないように、読み終わってから一覧に足す。
		_globals[name] = true
		if not _entry:
			_functions[name] = {"reads": _reads, "weight": _weight}
		return _entry

	func _block() -> void:
		_expect("{")
		_scopes.append({})
		while _problem.is_empty() and _peek() != "}" and not _peek().is_empty():
			_statement()
		_scopes.pop_back()
		_expect("}")

	func _statement() -> void:
		if not _enter():
			return
		var token := _peek()
		if token == "{":
			_block()
		elif token == ";":
			_next()
		elif token == "if":
			# else if の並びは、深さを増やさずに読む。長すぎる並びは Godot の翻訳で画面が止まるので 64 本まで。
			var chain := 0
			while _problem.is_empty():
				chain += 1
				if chain > 64:
					_fail("else if の並びは 64 本までです")
					return
				_expect("if")
				_expect("(")
				_expression()
				_expect(")")
				_body()
				if _peek() != "else":
					break
				_next()
				if _peek() != "if":
					_body()
					break
		elif token == "for":
			_for()
		elif token == "return":
			_next()
			if _peek() != ";":
				_expression()
			_expect(";")
		elif token == "break" or token == "continue":
			_next()
			_expect(";")
		elif token == "const" or (S.TYPES.has(token) and _peek(1) != "("):
			_declaration()
		else:
			_expression()
			_expect(";")
		_depth -= 1

	# if・else・for の中身（1つの文）。中の宣言は外に出さない。
	func _body() -> void:
		_scopes.append({})
		_statement()
		_scopes.pop_back()

	func _declaration() -> void:
		if _peek() == "const":
			_next()
		var type := _next()
		if not S.TYPES.has(type) or type == "void":
			_fail("変数の型が使えません：" + type)
			return
		while _problem.is_empty():
			var name := _new_name()
			if _peek() == "=":
				_next()
				_add(1)
				_expression()
			_declare(name)
			if _peek() != ",":
				break
			_next()
		_expect(";")

	# for (int i = 0; i < 数; i++) か i <= 数 だけ。
	func _for() -> void:
		if not _entry:
			_fail("繰り返しは入口の関数の中だけです")
			return
		_next()
		_expect("(")
		_expect("int")
		var name := _new_name()
		_expect("=")
		_expect("0")
		_expect(";")
		_expect(name)
		var compare := _next()
		if compare != "<" and compare != "<=":
			_fail("繰り返しの条件は %s < 数 か %s <= 数 だけです" % [name, name])
			return
		var limit := _next()
		if not limit.is_valid_int() or limit.length() > 9:
			_fail("繰り返しの回数は書いた10進の整数だけです")
			return
		_expect(";")
		_expect(name)
		_expect("++")
		_expect(")")
		if not _problem.is_empty():
			return
		var count := int(limit) + (1 if compare == "<=" else 0)
		var before := _times
		_times *= maxi(count, 1)
		if _times > S.LOOP_LIMIT:
			_fail("繰り返しの回数（入れ子は掛け算）は %d までです" % S.LOOP_LIMIT)
			return
		# 毎回の比較と ++、最初の代入も重みに数える。
		_add(2)
		_weight += before
		_scopes.append({name: true})
		_loop_names[name] = int(_loop_names.get(name, 0)) + 1
		_statement()
		_loop_names[name] -= 1
		_scopes.pop_back()
		_times = before

	func _expression() -> void:
		if not _enter():
			return
		# 左辺を先に読み、代入の記号が続けば書ける形かを確かめる。
		var start := _at
		_binary(1)
		if S.ASSIGNS.has(_peek()):
			_writable(start, _at)
			_next()
			_add(1)
			_expression()
		elif _peek() == "?":
			_next()
			_add(1)
			_expression()
			_expect(":")
			_expression()
		_depth -= 1

	func _binary(lowest: int) -> void:
		_unary()
		while _problem.is_empty() and S.BINARY.has(_peek()) and S.BINARY[_peek()] >= lowest:
			var strength: int = S.BINARY[_next()]
			_add(1)
			_binary(strength + 1)

	func _unary() -> void:
		var token := _peek()
		if token in ["+", "-", "!", "~", "++", "--"]:
			if not _enter():
				return
			_next()
			_add(1)
			var start := _at
			_unary()
			if token == "++" or token == "--":
				_writable(start, _at)
			_depth -= 1
			return
		var from := _at
		_primary()
		while _problem.is_empty():
			if _peek() == ".":
				_next()
				var member := _next()
				if not _is_swizzle(member) or _peek() == "(":
					_fail(". の後ろは xyzw・rgba・stpq だけです：" + member)
			elif _peek() == "++" or _peek() == "--":
				_writable(from, _at)
				_next()
				_add(1)
			else:
				break

	func _primary() -> void:
		var token := _next()
		if token == "(":
			_expression()
			_expect(")")
		elif token.is_empty():
			_fail("式の途中で終わっています")
		elif _is_number(token) or token == "true" or token == "false":
			pass
		elif _peek() == "(":
			_call(token)
		elif _visible(token) or token == "target_size" or (S.CONSTANTS.has(token) and not _globals.has(token)):
			pass
		elif S.SOURCES.has(token):
			_fail(token + " は texture・texelFetch・textureSize の最初にそのまま書くだけです")
		else:
			_fail("使えない名前です：" + token)

	func _call(name: String) -> void:
		var at := _at - 1
		_expect("(")
		if name == "texture" or name == "texelFetch" or name == "textureSize":
			var source := _next()
			if not S.SOURCES.has(source) or (_peek() != "," and _peek() != ")"):
				_fail(name + " の最初は src0〜src3 の字そのものだけです")
				return
			var index := S.SOURCES.find(source)
			_sources[index] = true
			var count := 1
			var first_comma := _at
			while _problem.is_empty() and _peek() == ",":
				_next()
				_expression()
				count += 1
			_expect(")")
			var wanted: int = 3 if name == "texelFetch" else 2
			if count != wanted:
				_fail("%s の引数は %d 個です" % [name, wanted])
				return
			var inner: String = {"texture": "ah_tex", "texelFetch": "ah_fetch", "textureSize": "ah_size"}[name]
			_emit[at] = inner + str(index)
			# src と最初の , は渡さない。
			_emit[at + 2] = ""
			_emit[first_comma] = ""
			if name == "textureSize":
				_add(1)
			else:
				_add(S.READ_WEIGHT)
				_reads += _times
			return
		if _functions.has(name):
			var helper: Dictionary = _functions[name]
			_add(1 + int(helper["weight"]))
			_reads += _times * int(helper["reads"])
		elif S.FUNCTIONS.has(name) or (S.TYPES.has(name) and name != "void"):
			_add(1)
		else:
			_fail("呼べない関数です（自分自身・後ろの関数・手伝いからの自作の関数は呼べません）：" + name)
			return
		# 手伝いの中からは、ほかの自作の関数を呼べない。
		if _functions.has(name) and not _entry:
			_fail("手伝いの関数は、ほかの自作の関数を呼べません：" + name)
			return
		var first := true
		while _problem.is_empty() and _peek() != ")":
			if not first:
				_expect(",")
			first = false
			_expression()
		_expect(")")

	# start〜end の語が「変数」か「変数.成分」の形で、書き換えてよい名前かを確かめる。
	func _writable(start: int, end: int) -> void:
		if not _problem.is_empty():
			return
		var name := _tokens[start]
		var plain := end - start == 1 or (end - start == 3 and _tokens[start + 1] == ".")
		if not plain or not _local(name):
			_fail("書き換えられるのは、関数の中の変数と引数だけです：" + name)
		elif int(_loop_names.get(name, 0)) > 0:
			_fail("繰り返しの %s は書き換えられません" % name)

	# 量を足す（繰り返しの中は回数を掛ける）。桁があふれないように頭打ちにする。
	func _add(weight: int) -> void:
		_weight = mini(_weight + weight * _times, 1 << 40)

	# これから宣言する名前を読む。
	func _new_name() -> String:
		var name := _next()
		if not name.is_valid_ascii_identifier():
			_fail("名前がありません：" + name)
		elif S.RESERVED.has(name) or S.TYPES.has(name) or S.FUNCTIONS.has(name) or S.SOURCES.has(name) \
				or S.CONSTANTS.has(name):
			_fail("この名前は使えません：" + name)
		elif _globals.has(name):
			_fail("同じ名前があります：" + name)
		elif int(_loop_names.get(name, 0)) > 0:
			_fail("繰り返しの %s と同じ名前は宣言できません" % name)
		return name

	func _declare(name: String) -> void:
		if _scopes.back().has(name):
			_fail("同じ名前があります：" + name)
		_scopes.back()[name] = true

	func _local(name: String) -> bool:
		for scope: Dictionary in _scopes:
			if scope.has(name):
				return true
		return false

	# 値として読める名前（変数・引数・uniform）。関数の名前は読めない。
	func _visible(name: String) -> bool:
		return _local(name) or (_globals.has(name) and not _functions.has(name))

	func _is_number(token: String) -> bool:
		var first := token.unicode_at(0)
		return (first >= 48 and first <= 57) or (first == 46 and token.length() > 1)

	func _is_swizzle(member: String) -> bool:
		if member.is_empty() or member.length() > 4:
			return false
		for letters: String in ["xyzw", "rgba", "stpq"]:
			var all := true
			for c in member:
				all = all and letters.contains(c)
			if all:
				return true
		return false

	func _enter() -> bool:
		_depth += 1
		if _depth > S.DEPTH_LIMIT:
			_fail("入れ子が深すぎます")
		return _problem.is_empty()

	func _peek(ahead := 0) -> String:
		return _tokens[_at + ahead] if _at + ahead < _tokens.size() else ""

	func _next() -> String:
		var token := _peek()
		if _at < _tokens.size():
			_at += 1
		return token

	func _expect(token: String) -> void:
		if not _problem.is_empty():
			return
		var got := _next()
		if got != token:
			_fail("「%s」が必要な所に「%s」があります" % [token, got])

	func _fail(problem: String) -> void:
		if _problem.is_empty():
			_problem = problem
		_at = _tokens.size()
