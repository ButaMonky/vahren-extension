# obj.pixelshader の守り（#2673 段階6d）。描かずに、文が掛けると決めたか（描画リストの "shader" の命令）で確かめる。
extends SceneTree

const Shaders := preload("res://scripts/strategy/cutscene_script_shader.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")

const STATE := "user://test_s6_shader_guard.cfg"
const A := "--[[shader@a:\nvec4 a(vec4 pos, vec2 uv) { return texture(src0, uv); }\n]]\n"
const B := "--[[shader@b:\nvec4 b(vec4 pos, vec2 uv) { return texture(src0, uv) * 0.5; }\n]]\n"
const C := "--[[shader@c:\nvec4 c(vec4 pos, vec2 uv) { return texture(src0, uv) * 0.25; }\n]]\n"
const CALL := "obj.pixelshader('a', 'object', 'object')"

var passed := 0
var failed := 0
var bridge: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	bridge = root.get_node("Bridge")
	var had := FileAccess.file_exists(bridge.SETTINGS_PATH)
	var saved := FileAccess.get_file_as_bytes(bridge.SETTINGS_PATH) if had else PackedByteArray()
	var on: bool = bridge.setting(Shaders.SETTING_KEY, false)
	_check(on, "設定の既定は入")
	Shaders.state_path = STATE
	DirAccess.remove_absolute(STATE)
	await _basic()
	await _budgets()
	await _trials()
	bridge.set_setting(Shaders.SETTING_KEY, on)
	if had:
		var file := FileAccess.open(bridge.SETTINGS_PATH, FileAccess.WRITE)
		file.store_buffer(saved)
		file.close()
	else:
		DirAccess.remove_absolute(bridge.SETTINGS_PATH)
	Shaders.restart()
	DirAccess.remove_absolute(STATE)
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# 文を動かして、描画リストの "shader" の命令を返す。
func _ops(source: String, options := {}) -> Array:
	var context := {"size": Vector2(100, 100)}
	if not options.is_empty():
		context["options"] = options
	var result := ScriptControl.run(source, ScriptControl.values_of({}, 0.5, 2.0, 1, context))
	_check(str(result.get("problem", "")).is_empty(), "文の誤り: %s" % result.get("problem", ""))
	return (result.get("list", []) as Array).filter(func(op: Dictionary) -> bool: return str(op.op) == "shader")


func _basic() -> void:
	var ops := _ops(A + CALL)
	_check(ops.size() == 1 and ops[0].run.shader is Shader and str(ops[0].buf) == "obj", "掛けると命令が1つ")
	_check(_ops(A + "if " + CALL + " then " + CALL + " end").size() == 2, "掛けたら true")
	# まだ無いバッファ・入力が5個・HLSL だけ・テキストの中は false。
	for source: String in ["obj.pixelshader('a', 'tempbuffer', 'object')", "obj.pixelshader('a', 'object', 'cache:no')",
			"obj.pixelshader('a', 'object', {'object','object','object','object','object'})",
			"obj.pixelshader('a', 'image:x.png', 'object')"]:
		_check(_ops(A + source).is_empty(), "false：" + source)
	_check(_ops("--[[pixelshader@a:\nfloat4 a() : SV_Target { return 1; }\n]]\n" + CALL).is_empty(), "HLSL だけは false")
	_check(_ops(A + CALL, {"no_pixels": true}).is_empty(), "テキストの中は何もしない")
	_check(_ops(A + "for i = 1, 20 do " + CALL + " end").size() == 16, "1回の文で 16 回まで")
	# 出力は 4096 まで。
	Shaders.begin(A, "x")
	_check(Shaders.request("a", "clamp", [], 4097, 10) == 0 and Shaders.request("a", "clamp", [], 4096, 10) == 1, "出力は縦横 4096 まで")
	Shaders.finish()
	# 翻訳は1コマに2個まで。残りは次のコマ。
	await process_frame
	Shaders.restart()
	DirAccess.remove_absolute(STATE)
	var all := A + B + C + CALL + "; obj.pixelshader('b', 'object', 'object'); obj.pixelshader('c', 'object', 'object')"
	_check(_ops(all).size() == 2 and Shaders.counts().compiles == 2, "1コマの翻訳は2個")
	await process_frame
	_check(_ops(all).size() == 3 and Shaders.counts().compiles == 3, "次のコマで残りを翻訳")
	# 起動中 64 個まで。
	var made := 0
	for i in 70:
		if i % 2 == 0:
			await process_frame
		var source := "--[[shader@n:\nvec4 n(vec4 pos, vec2 uv) { return vec4(%d.0); }\n]]\nobj.pixelshader('n', 'object')" % i
		made += _ops(source).size()
	_check(made == 61 and Shaders.counts().compiles == 64, "起動中の翻訳は 64 個まで %d %d" % [made, Shaders.counts().compiles])
	# 失敗した中身は二度と翻訳しない。
	await process_frame
	Shaders.restart()
	var broken := "--[[shader@z:\nvec4 z(vec4 pos, vec2 uv) { vec4 q = 1.0; return q; }\n]]\nobj.pixelshader('z', 'object')"
	_check(_ops(broken).is_empty() and Shaders.counts().compiles == 1, "翻訳の失敗は false")
	_check(_ops(broken).is_empty() and Shaders.counts().compiles == 1 and Shaders.counts().trials == 0, "失敗は二度と試さず、試し中に残らない")


func _budgets() -> void:
	DirAccess.remove_absolute(STATE)
	Shaders.restart()
	# 読み 200 回を 1000×1000 に：1回は通り（2億）、2回目は超える。
	var reads := "--[[shader@r:\nvec4 r(vec4 pos, vec2 uv) { vec4 a = vec4(0.0); for (int i = 0; i < 200; i++) { a += texture(src0, uv); } return a; }\n]]\n" \
		+ "obj.clearbuffer('tmp', 1000, 1000); "
	await process_frame
	var ops := _ops(reads + "obj.pixelshader('r', 'tempbuffer', 'object'); if not obj.pixelshader('r', 'tempbuffer', 'object') then obj.draw() end")
	_check(ops.size() == 1, "読みの合計を超えた分は素通し %d" % ops.size())
	await process_frame
	_check(_ops(reads + "obj.pixelshader('r', 'tempbuffer', 'object')").size() == 1, "次のコマはまた掛かる")
	# 計算の重み：重み 2000 くらいを 1920×1080 に2回（41億×2）は通り、3回目は超える。
	var heavy := "--[[shader@w:\nvec4 w(vec4 pos, vec2 uv) { float a = uv.x; for (int i = 0; i < 200; i++) { a += a * a + a; } return vec4(a); }\n]]\n"
	var checked := Shaders.lookup(heavy, "w")
	var fits := int(Shaders.FRAME_WEIGHT_LIMIT / (int(checked.weight) * 1920 * 1080))
	await process_frame
	ops = _ops(heavy + "obj.clearbuffer('tmp', 1920, 1080); for i = 1, %d do obj.pixelshader('w', 'tempbuffer') end" % (fits + 2))
	_check(fits >= 1 and ops.size() == fits, "計算の重みの合計を超えた分は素通し %d %d" % [ops.size(), fits])
	# 同じ帯でも描き手（子画面・場面の写し）や時刻が違えば、それぞれ数える。
	var single := reads + "obj.pixelshader('r', 'tempbuffer', 'object')"
	await process_frame
	Shaders.scope = "1:1"
	var first := _ops(single, {"frame_key": "5000|w"}).size()
	Shaders.scope = "1:2"
	var second := _ops(single, {"frame_key": "5000|w"}).size()
	Shaders.scope = ""
	_check(first == 1 and second == 0, "別の描き手は別に数える %d %d" % [first, second])
	await process_frame
	first = _ops(single, {"frame_key": "5000|w"}).size()
	second = _ops(single, {"frame_key": "4000|w"}).size()
	_check(first == 1 and second == 0, "別の時刻の描画は別に数える %d %d" % [first, second])
	# 同じ物を同じコマで作り直しても二重に数えない。
	var options := {"frame_key": "5000|w"}
	await process_frame
	var one := reads + "obj.pixelshader('r', 'tempbuffer', 'object')"
	_check(_ops(one, options).size() == 1 and _ops(one, options).size() == 1, "同じ物の作り直し")


func _trials() -> void:
	DirAccess.remove_absolute(STATE)
	Shaders.restart()
	await process_frame
	# 試し中のまま起動し直す（固まった形）と、その shader は止まる。ほかは動く。
	_check(_ops(A + CALL).size() == 1 and _recorded("trial") == 1, "使う前に試し中と記録する")
	Shaders.restart()
	_check(_ops(A + CALL).is_empty() and _recorded("blocked") == 1 and _recorded("trial") == 0, "起動し直すと止まる")
	await process_frame
	_check(_ops(B + "obj.pixelshader('b', 'object', 'object')").size() == 1, "ほかの shader は動く")
	Shaders.restart()
	# 切にすると false。切→入で止める一覧が空になる。
	bridge.set_setting(Shaders.SETTING_KEY, false)
	_check(_ops(A + CALL).is_empty(), "設定が切なら false")
	bridge.set_setting(Shaders.SETTING_KEY, true)
	await process_frame
	_check(_ops(A + CALL).size() == 1 and _recorded("blocked") == 0, "切→入で戻る")
	# 60 回の更新で消える（描くのをやめても数える）。
	for i in Shaders.TRIAL_FRAMES - 10:
		await process_frame
	_check(_recorded("trial") == 1, "60 回の前は残る")
	for i in 12:
		await process_frame
	_check(_recorded("trial") == 0, "60 回過ぎたら消える")
	Shaders.restart()
	await process_frame
	_check(_ops(A + CALL).size() == 1, "消えた後に起動し直しても動く")
	# 60 回の前に普通に終了（Bridge の _exit_tree）。
	_check(_recorded("trial") == 1, "試し中がある")
	bridge._exit_tree()
	_check(_recorded("trial") == 0, "普通に終わると消える")
	Shaders.restart()
	await process_frame
	_check(_ops(A + CALL).size() == 1, "次も動く")


# 記録のファイルにある数。
func _recorded(key: String) -> int:
	var file := ConfigFile.new()
	if file.load(STATE) != OK:
		return 0
	return (file.get_value("shader", key, []) as Array).size()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
