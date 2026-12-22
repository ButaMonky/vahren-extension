# スクリプト制御の shader@ の読み手と安全の検査（#2673 段階6c）を確かめる。
# 組み立てた文字は実際に Godot の Shader に通す（描画が要るので xvfb などで動かす）。
extends SceneTree

const Shaders := preload("res://scripts/strategy/cutscene_script_shader.gd")

const SAMPLE := """--track@bright:明るさ,-100,100,0
--[[pixelshader@psmain:
float bright : register(b0);
float4 psmain(float4 pos : SV_Position) : SV_Target { return float4(bright, 0, 0, 1); }
]]
--[[shader@psmain:
// 明るさを足す
uniform float bright; /* 定数 */
vec4 psmain(vec4 pos, vec2 uv) {
	vec4 c = texture(src0, uv);
	return vec4(c.rgb + bright, c.a);
}
]]
--[[computeshader@cs:
RWTexture2D<float4> dst : register(u0);
[numthreads(8, 8, 1)] void cs(uint3 id : SV_DispatchThreadID) {}
]]
obj.pixelshader("psmain", "object", "object", {bright / 100})
"""

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_reading()
	_forbidden()
	_loops()
	_escapes()
	_weights()
	_building()
	await _drawing()
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


# 入口の中身だけを書いた区切り。before は入口より前。
func _entry(inside: String, before := "") -> String:
	return "%s\nvec4 m(vec4 pos, vec2 uv) {\n%s\nreturn vec4(0.0);\n}\n" % [before, inside]


# 断られる。part があれば理由にその字がある。
func _no(source: String, label: String, part := "") -> void:
	var result := Shaders.check("m", source)
	var reason: String = result.get("problem", "")
	_check(not reason.is_empty() and (part.is_empty() or reason.contains(part)), "%s を断る（%s）" % [label, reason])


# 通り、組み立てた文字が Godot で翻訳できる。
func _yes(source: String, label: String, sampler := "clamp") -> Dictionary:
	var result := Shaders.check("m", source)
	_check(not result.has("problem"), "%s が通る（%s）" % [label, result.get("problem", "")])
	if not result.has("problem"):
		_check(_compiles(Shaders.build(result, sampler)), label + " が Godot で翻訳できる")
	return result


# 翻訳に失敗すると uniform の一覧が空になる。
func _compiles(code: String) -> bool:
	var shader := Shader.new()
	shader.code = code
	for item: Dictionary in shader.get_shader_uniform_list():
		if item["name"] == "ah_ok":
			return true
	return false


func _reading() -> void:
	var found := Shaders.read(SAMPLE)
	_check(found["shaders"].keys() == ["psmain"], "shader@ の定義を読む")
	_check(found["hlsl"] == {"psmain": ["pixelshader"], "cs": ["computeshader"]}, "HLSL の区切りを分ける")
	var result := Shaders.lookup(SAMPLE, "psmain")
	_check(result.get("uniforms", []) == [{"name": "bright", "type": "float", "size": 1}], "uniform を読む")
	_check(result.get("reads") == 1 and result.get("sources") == [0], "読みの数と使う入力")
	var only := Shaders.lookup(SAMPLE, "cs")
	_check(only.get("kind") == "hlsl" and only.get("hlsl") == ["computeshader"]
		and str(only.get("problem")).contains("shader@"), "HLSL だけと分かる")
	_check(Shaders.lookup(SAMPLE, "none").get("kind") == "missing", "無い名前")
	_check(Shaders.lookup(SAMPLE, "psmain@x").get("kind") == "name", "名前@スクリプト名は使えない")
	_check(Shaders.lookup(SAMPLE.replace("\n", "\r\n"), "psmain").has("code"), "改行が CRLF でも読む")
	var body := "vec4 m(vec4 pos, vec2 uv) { return vec4(1.0); }"
	var section := "--[[shader@m:\n%s\n]]\n" % body
	for hidden: String in ["-- " + section, "a = [==[\n" + section + "]==]\n", "--[==[\n" + section + "]==]\n"]:
		_check(Shaders.read(hidden)["shaders"].is_empty(), "注釈や文字の中の区切りは読まない")
	_check(Shaders.read("a = \"--[[\" b = '\\'' \n" + section)["shaders"].has("m"), "文字の後の区切りは読む")
	_check(Shaders.read("--[[shader@m:\n" + body)["shaders"]["m"] == "", "閉じていない区切りは使わない")
	var many := ""
	for i in 9:
		many += "--[[shader@s%d:\n%s\n]]\n" % [i, body]
	var nine := Shaders.read(many)
	_check(nine["shaders"].size() == 8 and nine["problems"].size() == 1, "区切りは8個まで")
	_check(Shaders.lookup(many, "s8").get("kind") == "rejected", "9個目は断る")
	var big := "--[[shader@m:\n%s\n//%s\n]]\n" % [body, "a".repeat(16 * 1024)]
	_check(Shaders.lookup(big, "m").get("kind") == "rejected", "16 KiB を超える区切りは断る")
	_check(Shaders.lookup("--[[shader@m:\n%s\n]]\n--[[shader@m:\nx\n]]" % body, "m").has("code"), "同じ名前は最初")
	Shaders.report("試験の知らせ")


func _forbidden() -> void:
	for word: String in ["shader_type", "render_mode", "varying", "global", "instance", "group_uniforms",
			"stencil_mode", "struct", "while", "do", "switch", "TIME", "out", "inout", "discard", "sampler2D",
			"isampler2D", "usampler2D", "SCREEN_UV", "SCREEN_TEXTURE", "hint_screen_texture", "ah_ok", "ah_tex0"]:
		_no(_entry("float a = %s;" % word), word, "使えません")
	_no(_entry("", "#include \"res://a.gdshaderinc\""), "#include")
	_no(_entry("if (true) ;" + " else if (true) ;".repeat(64)), "長すぎる else if の並び", "64 本まで")
	_yes(_entry("if (true) ;" + " else if (true) ;".repeat(63)), "else if の並び 64 本")
	_no(_entry("", "#define A 1"), "#define")
	_no(_entry("float a = 1.0 \\\n;"), "逆斜線")
	_no(_entry("float a[4];"), "配列")
	_no(_entry("", "shader_type spatial;"), "shader_type の行")
	_no(_entry("", "sh/**/ader_type spatial;"), "注釈で分けた shader_type")
	_no(_entry("", "shader_type\n\tspatial;"), "改行で分けた shader_type")
	_no(_entry("float a = TI/**/ME;"), "注釈で分けた TIME")
	_no(_entry("float a = TI\nME;"), "改行で分けた TIME")
	_no(_entry("wh/**/ile (true) {}"), "注釈で分けた while")
	_no(_entry("float a = 1.0 /* x */ + TIME;"), "注釈の後の TIME")
	_no(_entry("/* x */ while /* y */ (true) {}"), "注釈に挟んだ while", "while")
	for uniform: String in ["uniform int a;", "uniform mat4 a;", "uniform float a = 1.0;",
			"uniform float a : source_color;", "uniform float a, b;", "uniform highp float a;"]:
		_no(_entry("", uniform), uniform)
	_no(_entry("float a = COLOR.r;"), "Godot の組み込みの COLOR", "使えない名前")
	_no(_entry("float a = texture(TEXTURE, uv).r;"), "TEXTURE を読む")
	_no(_entry("float a = FRAGCOORD.x;"), "FRAGCOORD")
	_no(_entry("float a = textureLod(src0, uv, 0.0).r;"), "一覧に無い関数")
	_no(_entry("vec4 a = textureGrad(src0, uv, uv, uv);"), "一覧に無い関数2")
	for name: String in ["vertex", "fragment", "light", "start", "process", "sky", "fog"]:
		_no(_entry("", "void %s() {}" % name), name + " という関数", "使えません")
	_no(_entry("float a = uv.length();"), "メソッドの呼び出し")
	_no(_entry("float a = uv.q2;"), "成分でない名前")
	_no(_entry("float a = 1.0, b = (a, 2.0);"), "カンマの式")
	_no(_entry("float a = \"x\";"), "文字列")
	_no(_entry("int a = 010;"), "0 で始まる数")
	_no(_entry("float a = 1abc;"), "数の後の字")
	_no(_entry("float a = 2f;"), "小数点の無い f")
	_no(_entry("float a = 1.0lf;"), "知らない数の尾")
	_no(_entry("float4 a;"), "HLSL の型")
	_no("vec4 m(vec4 pos) { return pos; }", "入口の形", "入口")
	_no("vec3 m(vec4 pos, vec2 uv) { return pos.xyz; }", "入口の戻り値", "入口")
	_no("float f() { return 1.0; }", "入口が無い", "ありません")
	_no(_entry("") + "float f() { return 1.0; }", "入口より後ろの関数", "後ろ")
	_no(_entry("") + _entry(""), "入口が2つ")
	_no(_entry("", "float f() { return 1.0; }\nfloat f() { return 2.0; }"), "同じ名前の関数", "同じ名前")
	_no(_entry("", "uniform float a;\nfloat a() { return 1.0; }"), "uniform と同じ名前の関数", "同じ名前")
	for name: String in ["sin", "texture", "src0", "target_size", "vec4", "PI"]:
		_no(_entry("", "float %s() { return 1.0; }" % name), name + " と同じ名前の関数")
		_no(_entry("float %s = 1.0;" % name), name + " と同じ名前の変数")
	_no(_entry("uniform float a;"), "関数の中の uniform")
	_no(_entry("float a = 1.0; float a = 2.0;"), "同じ名前の変数")
	_no(_entry("float a = a;"), "宣言の前の変数")
	_no(_entry("if (true) float a = 1.0; float b = a;"), "if の中の変数を外で読む")
	_no(_entry("uniform_x = 1.0;"), "知らない変数への代入")
	_no(_entry("k = 1.0;", "uniform float k;"), "uniform への代入")
	_no(_entry("PI = 1.0;"), "定数への代入")
	_no(_entry("float a = " + "(".repeat(2000) + "1.0" + ")".repeat(2000) + ";"), "深い括弧", "深すぎ")
	_no(_entry("float a = " + "- ".repeat(2000) + "1.0;"), "深い単項", "深すぎ")
	_no(_entry("{".repeat(2000) + "}".repeat(2000)), "深い {", "深すぎ")
	_no(_entry("float a; a" + " = a".repeat(2000) + ";"), "深い代入", "深すぎ")
	# 読み手の再帰が一番深くなる形（強さの順の演算子を並べて括弧を重ねる）でも落ちない。
	var ladder := "1 || 1 && 1 | 1 ^ 1 & 1 == 1 < 1 << 1 + 1 * ("
	_no(_entry("int a = " + ladder.repeat(100) + "1" + ")".repeat(100) + ";"), "一番深い式", "深すぎ")
	for cut: String in ["vec4 m(vec4 pos, vec2 uv) {", "vec4 m(vec4 pos, vec2 uv) { float a = 1.0 +",
			"vec4 m(vec4 pos, vec2 uv) { if (", "vec4 m(vec4 pos, vec2 uv) { for (int", "uniform float",
			"vec4 m(vec4 pos,", "vec4 m(vec4 pos, vec2 uv) { texture(src0,", ""]:
		_no(cut, "途中で終わる文「%s」" % cut)


func _loop(head: String, body := "") -> String:
	return _entry("for (%s) { %s }" % [head, body])


func _loops() -> void:
	_yes(_loop("int i = 0; i < 256; i++", "float a = float(i);"), "256 回")
	_yes(_loop("int k = 0; k <= 255; k++"), "<= の 256 回")
	_no(_loop("int i = 0; i < 257; i++"), "257 回", "256")
	_no(_loop("int i = 0; i <= 256; i++"), "<= の 257 回", "256")
	_yes(_loop("int i = 0; i < 16; i++", "for (int j = 0; j < 16; j++) {}"), "16x16")
	_no(_loop("int i = 0; i < 2; i++", "for (int j = 0; j < 129; j++) {}"), "入れ子の掛け算 258", "256")
	_no(_loop("int i = 0; i < 0; i++", "for (int j = 0; j < 100000; j++) {}"), "0 回の中の大きい繰り返し")
	_no(_entry("while (true) {}"), "while")
	_no(_entry("do {} while (true);"), "do")
	_no(_entry("int n = 4; for (int i = 0; i < n; i++) {}"), "数字でない上限", "整数")
	_no(_entry("for (int i = 0; i < k; i++) {}", "uniform float k;"), "uniform の上限")
	for head: String in ["int i = 0; i > 4; i++", "int i = 0; i != 4; i++", "int i = 0; i < 4 || true; i++",
			"int i = 0; i < 4 + 1000; i++", "int i = 0; 4 > i; i++", "int i = 0; i < 4; i--", "int i = 0; i < 4; ++i",
			"int i = 0; i < 4; i += 1", "int i = 1; i < 4; i++", "int i = 0; i < 0x10; i++", "int i = 0; i < 4u; i++",
			"int i = 0; i < -1; i++", "int i = 0; ; i++", ";;", "float i = 0; i < 4; i++",
			"int i = 0; j < 4; i++", "int i = 0; i < 4; j++", "int i = 0; i < 99999999999999999999; i++"]:
		_no(_loop(head), head)
	for write: String in ["i = 0;", "i += 1;", "i -= 1;", "i++;", "++i;", "i--;", "--i;", "i.x = 1;",
			"int i = 0;", "if (true) { int i = 0; }", "int a = i = 0;", "int a = i++;", "(i) = 0;", "-i = 0;"]:
		_no(_loop("int i = 0; i < 4; i++", write), "i の書き換え " + write)
	_no(_loop("int i = 0; i < 4; i++", "for (int i = 0; i < 4; i++) {}"), "入れ子の同じ i")
	_yes(_entry("for (int i = 0; i < 4; i++) {} for (int i = 0; i < 4; i++) { break; }"), "並んだ繰り返し")
	_no(_entry("", "float f() { for (int i = 0; i < 4; i++) {} return 1.0; }"), "手伝いの中の繰り返し", "入口")
	_no(_entry("", "float f() { return 1.0; }\nfloat g() { return f(); }"), "手伝いから手伝い", "呼べません")
	var sum := "float a = 0.0; for (int i = 0; i < 256; i++) { a += texture(src0, uv).r; }"
	_check(_yes(_entry(sum), "読み 256").get("reads") == 256, "読み 256 を数える")
	_no(_entry(sum + " a += texture(src1, uv).r;"), "読み 257", "読み")
	_no(_entry("float a = 0.0; for (int i = 0; i < 129; i++) { a += f(uv); }",
		"float f(vec2 p) { return texture(src0, p).r + texelFetch(src0, ivec2(0), 0).r; }"), "手伝いの読みも数える", "読み")


func _escapes() -> void:
	_no(_entry("vec4 a = m(pos, uv);"), "入口の自己呼び出し", "呼べない")
	_no(_entry("", "float f() { return m(vec4(0.0), vec2(0.0)).r; }"), "手伝いから入口", "呼べない")
	_no(_entry("", "float f(float a) { return f(a); }"), "手伝いの再帰", "呼べない")
	_no(_entry("", "float f() { return g(); }\nfloat g() { return f(); }"), "互いに呼ぶ", "呼べない")
	_no(_entry("", "void f(out float a) { a = 1.0; }"), "out の引数", "out")
	_no(_entry("", "void f(inout float a) { a = 1.0; }"), "inout の引数", "inout")
	_no(_entry("", "void f(in/**/out float a) { a = 1.0; }"), "注釈で分けた inout")
	_no(_entry("", "float f(sampler2D s) { return texture(s, vec2(0.0)).r; }"), "sampler の引数", "sampler2D")
	_no(_entry("", "float f(vec4 s) { return texture(s, vec2(0.0)).r; }"), "引数を読む", "字そのもの")
	for first: String in ["pos", "(src0)", "true ? src0 : src1", "src0.x", "src4", "TEXTURE", "f()"]:
		_no(_entry("vec4 a = texture(%s, uv);" % first), "texture の第1引数 " + first)
		_no(_entry("vec4 a = texelFetch(%s, ivec2(0), 0);" % first), "texelFetch の第1引数 " + first)
		_no(_entry("ivec2 a = textureSize(%s, 0);" % first), "textureSize の第1引数 " + first)
	_no(_entry("vec4 a = src0;"), "src を値にする")
	_no(_entry("float a = sin(src0);"), "src を関数に渡す")
	_no(_entry("src0 = src1;"), "src への代入")
	_no(_entry("vec4 a = texture(src0, uv, 1.0);"), "texture の引数3つ", "引数")
	_no(_entry("vec4 a = texture(src0);"), "texture の引数1つ", "引数")
	_no(_entry("vec4 a = te/**/xture(src0, uv);"), "注釈で分けた texture")
	_no(_entry("vec4 a = texture(sr/**/c0, uv);"), "注釈で分けた src0")
	_no(_entry("float a = ｓin(1.0);"), "全角の字", "ASCII")
	_no(_entry("float a = 1.0;　"), "全角の空白", "ASCII")
	_no(_entry("float a = 1.0;" + String.chr(12)), "改ページの字", "ASCII")
	_no(_entry("") + "/* 閉じない", "閉じていない /*", "閉じていない")
	_no(_entry("/*/ float a;"), "/*/ は閉じていない", "閉じていない")
	# // の中の /* は注釈の始まりではなく、次の行は生きている。
	_no(_entry("// /*\nfloat a = TIME;\n// */"), "// の中の /*", "TIME")
	_no(_entry("/* // */ float a = TIME;"), "/* の中の //", "TIME")


func _weights() -> void:
	var heavy := "sin(pow(a, a)) + ".repeat(40) + "a"
	_no(_entry("float a = 0.5; for (int i = 0; i < 256; i++) { a += %s; }" % heavy), "繰り返しの重い式", "重み")
	_no(_entry("float a = 0.0;" + " a += f(a);".repeat(300),
		"float f(float x) { return %s; }" % "sin(x) * ".repeat(20).trim_suffix(" * ")), "重い手伝いを何百回", "重み")
	_no(_entry("float a = 0.5; for (int i = 0; i < 16; i++) { for (int j = 0; j < 16; j++) { %s } }"
		% "a = -a * a + a * a - a;".repeat(6)), "入れ子の重み", "重み")
	var sides := "float a = 0.0; for (int i = 0; i < 16; i++) { for (int j = 0; j < 16; j++) { if (a > 0.0) {%s} else {%s} } }"
	var eight := " a = a + 1.0;".repeat(8)
	_check(Shaders.check("m", _entry(sides % [eight, ""])).has("code"), "if の片側だけなら上限の内")
	_no(_entry(sides % [eight, eight]), "if の両側を足す", "重み")
	_no(_entry(sides.replace("if (a > 0.0) {%s} else {%s}", "a = a > 0.0 ? %s : %s;")
		% ["a" + " + a".repeat(16), "a" + " + a".repeat(16)]), "?: の両側を足す", "重み")
	var blur := "vec4 s = vec4(0.0); for (int x = 0; x < 8; x++) { for (int y = 0; y < 8; y++) {" \
		+ " s += texture(src0, uv + vec2(float(x) - 3.5, float(y) - 3.5) / vec2(textureSize(src0, 0))); } }" \
		+ " return s / 64.0;"
	var result := _yes(_entry(blur), "64 回の読みのぼかし")
	_check(result.get("reads") == 64 and result.get("weight", 9999) < 2000, "ぼかしの量 %s" % result.get("weight"))
	# 代入1＋sin 1＝1行が 2。
	var exact := _entry("float a;" + " a = sin(1.0);".repeat(1000))
	_check(Shaders.check("m", exact).get("weight") == 2001, "重みの数え方（最後の vec4 も1）")
	var at_limit := "float a = 0.0; for (int i = 0; i < 16; i++) { for (int j = 0; j < 16; j++) {%s} }"
	_check(Shaders.check("m", _entry(at_limit % " a = a + 1.0;".repeat(14))).has("code"), "上限の内")
	_no(_entry(at_limit % " a = a + 1.0;".repeat(15)), "上限の外", "重み")
	var reads := Shaders.check("m", _entry("vec4 a = texture(src0, uv);"))
	_check(reads.get("weight") == 10, "texture は 8（代入1・vec4 1 で %s）" % reads.get("weight"))


func _building() -> void:
	_check(Shaders.pack([{"name": "a", "size": 1}, {"name": "b", "size": 3}, {"name": "c", "size": 2},
		{"name": "d", "size": 4}], [1, 2.0, 3.0, 4.0, NAN, "x", 7.0]) == {"a": 1.0, "b": Vector3(2, 3, 4),
		"c": Vector2(0, 0), "d": Vector4(7, 0, 0, 0)}, "定数を順に詰め、足りない分は 0")
	_check(Shaders.pack([{"name": "a", "size": 2}], [1, 2, 3]) == {"a": Vector2(1, 2)}, "余りは捨てる")
	var body := "uniform vec3 tint;\n// 日本語の注釈 shader_type spatial;\n/* #include render_mode */\n" \
		+ _entry("vec4 c = texture(src0, uv); c.rgb *= tint; c += texelFetch(src1, ivec2(pos.xy), 0);"
		+ " ivec2 s = textureSize(src2, 0); return c + texture(src3, uv / target_size);")
	for sampler: String in Shaders.SAMPLERS:
		var result := _yes(body, "日本語の注釈と4つの入力 " + sampler, sampler)
		var code := Shaders.build(result, sampler)
		_check(code.count("shader_type") == 1 and code.count("render_mode") == 1 and not code.contains("#")
			and not code.contains("日本語"), "組み立てた文字に利用者の注釈が残らない " + sampler)
		_check(code.contains("ah_tex0 ( uv )") and not code.contains("texture ( "), "texture を置き換える " + sampler)
		_check(result.get("sources") == [0, 1, 2, 3], "使う入力の番号")
	_no(_entry("target_size = vec2(1.0);"), "target_size への代入")
	_check(Shaders.build({"problem": "x"}) == "", "断った結果は組み立てない")
	# 使える関数と型が全部 Godot で翻訳できること。
	var every := "float f = uv.x; vec2 v = uv; vec3 t = pos.xyz; vec4 q = pos; mat2 m2 = mat2(1.0);\n"
	every += "mat3 m3 = mat3(1.0); mat4 m4 = mat4(1.0); int n = int(f); uint u = uint(n); bool b = bool(n);\n"
	every += "ivec2 i2 = ivec2(n); ivec3 i3 = ivec3(n); ivec4 i4 = ivec4(n); uvec2 u2 = uvec2(u);\n"
	every += "uvec3 u3 = uvec3(u); uvec4 u4 = uvec4(u); bvec2 b2 = bvec2(b); bvec3 b3 = bvec3(b); bvec4 b4 = bvec4(b);\n"
	for name: String in ["sin", "cos", "tan", "asin", "acos", "atan", "sinh", "cosh", "tanh", "asinh", "acosh",
			"atanh", "exp", "log", "exp2", "log2", "sqrt", "inversesqrt", "abs", "sign", "floor", "round", "roundEven",
			"trunc", "ceil", "fract", "radians", "degrees", "dFdx", "dFdy", "fwidth", "normalize"]:
		every += "v = %s(v);\n" % name
	for name: String in ["pow", "mod", "min", "max", "step", "reflect", "atan"]:
		every += "v = %s(v, v);\n" % name
	every += "v = clamp(v, v, v); v = mix(v, v, f); v = smoothstep(v, v, v); v = faceforward(v, v, v);\n"
	every += "v = refract(v, v, f); b2 = isnan(v); b2 = isinf(v); f = length(v) + distance(v, v) + dot(v, v);\n"
	every += "t = cross(t, t); m2 = matrixCompMult(m2, m2); m2 = outerProduct(v, v); m2 = transpose(m2);\n"
	every += "f = determinant(m2); m2 = inverse(m2); b2 = lessThan(v, v); b2 = greaterThan(v, v);\n"
	every += "b2 = lessThanEqual(v, v); b2 = greaterThanEqual(v, v); b2 = equal(v, v); b2 = notEqual(v, v);\n"
	every += "b = any(b2) || all(b2) && !b; b2 = not(b2); i2 = floatBitsToInt(v); u2 = floatBitsToUint(v);\n"
	every += "v = intBitsToFloat(i2); v = uintBitsToFloat(u2);\n"
	every += "n = (n << 1 | n >> 1) & ~n ^ n % 3; n += 1; n -= 1; n *= 2; n /= 2; n %= 5; n &= 7; n |= 1;\n"
	every += "n ^= 2; n <<= 1; n >>= 1; n++; --n; u = 3u + 0xFFu; f = 1. + .5 + 1e3 + 1.5e-3 + 2e1f + 1.0f + 2.E+1;\n"
	every += "const float k = PI + TAU + E; f = b ? f : (f > 0.0 ? k : -f);\n"
	every += "if (f < 0.0) f = 1.0; else if (f <= 1.0) { f = 2.0; } else if (f >= 2.0) ; else f = 3.0;\n"
	every += "for (int i = 0; i < 2; i++) { if (i == 1) continue; if (i != 0) break; }\n"
	_yes(_entry(every), "使える物の全部")
	_yes("float h(const float a, in vec2 p) { return a + p.x; }\nvoid e() { return; }\n"
		+ "vec4 m(vec4 pos, vec2 uv) { e(); return vec4(h(1.0, uv)); }", "手伝いの関数")


# 実際に描いて、GPU の翻訳と結果を確かめる。
func _drawing() -> void:
	var invert := Shaders.check("m", "uniform float add;\nvec4 m(vec4 pos, vec2 uv) {\n"
		+ "vec4 c = texture(src0, uv); vec4 d = texelFetch(src0, ivec2(pos.xy), 0);\n"
		+ "return vec4(1.0 - c.r + add, d.g, pos.x / target_size.x, 1.0); }")
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.8, 0.6, 0.0, 1.0))
	for sampler: String in Shaders.SAMPLERS:
		var shader := Shader.new()
		shader.code = Shaders.build(invert, sampler)
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("src0", ImageTexture.create_from_image(image))
		material.set_shader_parameter("target_size", Vector2(4, 4))
		material.set_shader_parameter("add", Shaders.pack(invert["uniforms"], [0.2])["add"])
		var view := SubViewport.new()
		view.size = Vector2i(4, 4)
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var rect := ColorRect.new()
		rect.size = Vector2(4, 4)
		rect.material = material
		view.add_child(rect)
		root.add_child(view)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var got := view.get_texture().get_image().get_pixel(1, 1)
		_check(absf(got.r - 0.4) < 0.02 and absf(got.g - 0.6) < 0.02 and absf(got.b - 0.375) < 0.02,
			"描いた画素が合う %s %s" % [sampler, got])
		view.queue_free()
		await process_frame
