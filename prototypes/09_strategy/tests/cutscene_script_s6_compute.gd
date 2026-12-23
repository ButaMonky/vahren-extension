# obj.computeshader（#2673 段階6e）。同じ名前の shader@ が最初の出力に pixelshader と同じように掛かることを、実際の画素で確かめる。
# 守り（設定・固まった記録・翻訳の数・1コマの合計・出力の大きさ・16 回・uniform 64）が同じに効くことも確かめる。
# 物は中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓。Canvas と PreviewCanvas の両方で見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Shaders := preload("res://scripts/strategy/cutscene_script_shader.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")

const TOLERANCE := 4
const STATE := "user://test_s6_compute.cfg"
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const SOLID := Color("#e69933")
const INV := "--[[shader@inv:\nvec4 inv(vec4 pos, vec2 uv) { vec4 c = texture(src0, uv); return vec4(vec3(1.0) - c.rgb, c.a); }\n]]\n"
const HLSL := "--[[computeshader@inv:\nRWTexture2D<float4> o : register(u0);\n[numthreads(8,8,1)] void inv(uint3 id : SV_DispatchThreadID) { o[id.xy] = 1; }\n]]\n"
const CALL := "obj.computeshader('inv', 'object', 'object', {}, 50, 25, 1)"

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK
var bridge: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	bridge = root.get_node("Bridge")
	var had := FileAccess.file_exists(bridge.SETTINGS_PATH)
	var saved := FileAccess.get_file_as_bytes(bridge.SETTINGS_PATH) if had else PackedByteArray()
	var on: bool = bridge.setting(Shaders.SETTING_KEY, true)
	bridge.set_setting(Shaders.SETTING_KEY, true)
	Shaders.state_path = STATE
	DirAccess.remove_absolute(STATE)
	Shaders.restart()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show([])
		background = (await _read([Vector2(1800, 60)]))[0]
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	await _guards()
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


func _pixels(label: String) -> void:
	var centre := Vector2(800, 400)
	var aside := Vector2(1100, 400)
	var left := Vector2(620, 400)
	var inverted := Color8(25, 102, 204)

	# 端の画素も掛かる（数X・Y・Z は読み飛ばす）。
	var got: Array = await _script(INV + CALL, [centre, Vector2(603, 303), Vector2(997, 497), aside])
	_check(_near(got[0], inverted) and _near(got[1], inverted) and _near(got[2], inverted) and _empty(got[3]),
		"%s 反転 %s %s %s" % [label, got[0].to_html(false), got[1].to_html(false), got[2].to_html(false)])
	got = await _script(INV + "if obj.computeshader('inv', 'object', 'object', {}, 1, 1, 1) then obj.draw(150, 0) end", [aside, left])
	_check(_near(got[0], inverted) and _empty(got[1]), "%s 掛けたら true %s" % [label, got[0].to_html(false)])
	# HLSL の区切りが残っていても、同じ名前の shader@ を使う。
	got = await _script(HLSL + INV + CALL, [centre])
	_check(_near(got[0], inverted), "%s HLSL と並べた shader@ %s" % [label, got[0].to_html(false)])
	# 出力が複数：最初だけ変わる。
	var two := "obj.clearbuffer('tmp', 400, 200, 0x00ff00); " \
		+ "obj.computeshader('inv', {'object', 'tempbuffer'}, 'object', {}, 1, 1, 1); "
	got = await _script(INV + two, [centre])
	_check(_near(got[0], inverted), "%s 出力の1つ目 %s" % [label, got[0].to_html(false)])
	got = await _script(INV + two + "obj.copybuffer('obj', 'tmp')", [centre])
	_check(_near(got[0], Color.GREEN), "%s 出力の2つ目は変えない %s" % [label, got[0].to_html(false)])
	# 定数と、8番目のサンプラー（clip は外が透明、省くと端の色）。
	var konst := "--[[shader@k:\nuniform vec3 c;\nvec4 k(vec4 pos, vec2 uv) { return vec4(c, 1.0); }\n]]\n"
	got = await _script(konst + "obj.computeshader('k', 'object', nil, {0, 1, 0}, 1, 1, 1)", [centre])
	_check(_near(got[0], Color.GREEN), "%s 定数 %s" % [label, got[0].to_html(false)])
	var wide := "--[[shader@wide:\nvec4 wide(vec4 pos, vec2 uv) { return texture(src0, uv * 2.0 - 0.5); }\n]]\n"
	got = await _script(wide + "obj.computeshader('wide', 'object', 'object', {}, 1, 1, 1, 'clip')", [left, centre])
	_check(_empty(got[0]) and _near(got[1], SOLID), "%s sampler clip %s" % [label, got[0].to_html(false)])
	got = await _script(wide + "obj.computeshader('wide', 'object', 'object', {}, 1, 1, 1)", [left])
	_check(_near(got[0], SOLID), "%s sampler の既定は clamp %s" % [label, got[0].to_html(false)])

	# 掛けない時は false で素通し。文の残りは動く。
	var broken := "--[[shader@broken:\nvec4 broken(vec4 pos, vec2 uv) { vec4 c = 1.0; return c; }\n]]\n"
	var loop := "--[[shader@loop:\nvec4 loop(vec4 pos, vec2 uv) { while (true) {} return vec4(1.0); }\n]]\n"
	for pair: Array in [["HLSL だけ", HLSL, "inv"], ["翻訳の失敗", broken, "broken"], ["検査で断る", loop, "loop"],
			["無い名前", INV, "nothing"], ["名前@スクリプト名", INV, "inv@other"]]:
		got = await _script(pair[1] + "if obj.computeshader('%s', 'object', 'object', {}, 1, 1, 1) == false then obj.draw(150, 0) end" % pair[2],
			[aside, left])
		_check(_near(got[0], SOLID) and _empty(got[1]), "%s %s は false %s" % [label, pair[0], got[0].to_html(false)])
	bridge.set_setting(Shaders.SETTING_KEY, false)
	got = await _script(INV + CALL + "; obj.ox = 0", [centre])
	_check(_near(got[0], SOLID), "%s 設定が切なら素通し %s" % [label, got[0].to_html(false)])
	bridge.set_setting(Shaders.SETTING_KEY, true)


func _guards() -> void:
	DirAccess.remove_absolute(STATE)
	Shaders.restart()
	await process_frame
	var ops := _ops(INV + CALL)
	_check(ops.size() == 1 and ops[0].run.shader is Shader and str(ops[0].buf) == "obj" and str(ops[0].blend) == "copy",
		"命令が1つ")
	_check(_recorded("trial") == 1, "使う前に試し中と記録する")
	# まだ無いバッファ・空の出力の表・入力が5個・テキストの中は false。
	for source: String in ["obj.computeshader('inv', 'tempbuffer', 'object', {}, 1, 1, 1)",
			"obj.computeshader('inv', {}, 'object', {}, 1, 1, 1)", "obj.computeshader('inv')",
			"obj.computeshader('inv', 'object', {'object','object','object','object','object'}, {}, 1, 1, 1)"]:
		_check(_ops(INV + source).is_empty(), "false：" + source)
	_check(_ops(INV + CALL, {"no_pixels": true}).is_empty(), "テキストの中は何もしない")
	_check(_ops(INV + "for i = 1, 20 do " + CALL + " end").size() == 16, "1回の文で 16 回まで")
	_check(_ops(INV + "for i = 1, 10 do obj.pixelshader('inv', 'object', 'object'); " + CALL + " end").size() == 16,
		"16 回は pixelshader と合わせて")
	# 書き直しの知らせ：HLSL だけ・無い名前では出る（同じ文は1回だけ）。翻訳の失敗・検査で断る時と、設定が切の時は出ない。
	var hint := "compute は1画素ずつの shader@ に書き直してください"
	var hints := func() -> int:
		return Shaders._reported.keys().filter(func(text: String) -> bool: return text.begins_with(hint)).size()
	Shaders._reported.clear()
	_ops(HLSL + "obj.computeshader('inv', 'object', 'object', {}, 1, 1, 1)")
	_ops(HLSL + "obj.computeshader('inv', 'object', 'object', {}, 1, 1, 1)")
	_check(hints.call() == 1 and Shaders._reported.keys()[0].contains("inv"), "HLSL だけは書き直しを1回知らせる")
	_ops(INV + "obj.computeshader('nothing', 'object', 'object', {}, 1, 1, 1)")
	_check(hints.call() == 2, "無い名前も知らせる")
	Shaders._reported.clear()
	_ops("--[[shader@broken:\nvec4 broken(vec4 pos, vec2 uv) { vec4 c = 1.0; return c; }\n]]\nobj.computeshader('broken', 'object', 'object', {}, 1, 1, 1)")
	_ops("--[[shader@loop:\nvec4 loop(vec4 pos, vec2 uv) { while (true) {} return vec4(0.0); }\n]]\nobj.computeshader('loop', 'object', 'object', {}, 1, 1, 1)")
	_check(hints.call() == 0, "翻訳の失敗・検査で断る時は書き直しの知らせを出さない")
	bridge.set_setting(Shaders.SETTING_KEY, false)
	_ops(HLSL + "obj.computeshader('inv', 'object', 'object', {}, 1, 1, 1)")
	_check(hints.call() == 0, "設定が切なら知らせない")
	bridge.set_setting(Shaders.SETTING_KEY, true)
	# 大きさの上限は、Lua のバッファでは作れないので呼び口で確かめる（obj.computeshader はこの関数を通る）。
	Shaders.begin(INV, "x")
	ScriptControl._compute_body = INV
	_check(ScriptControl._compute_request("inv", "clamp", [], 4097, 10) == 0
		and ScriptControl._compute_request("inv", "clamp", [], 4096, 10) == 1, "出力は縦横 4096 まで")
	ScriptControl._compute_body = ""
	Shaders.finish()
	var many := ""
	for i in 65:
		many += "uniform float u%d;\n" % i
	_check(_ops("--[[shader@m:\n" + many + "vec4 m(vec4 pos, vec2 uv) { return vec4(u0); }\n]]\nobj.computeshader('m', 'object')").is_empty(),
		"uniform 65 個は断る")
	# 固まった形で起動し直すと、compute でも止まる。
	Shaders.restart()
	_check(_ops(INV + CALL).is_empty() and _recorded("blocked") == 1, "起動し直すと止まる")
	bridge.set_setting(Shaders.SETTING_KEY, false)
	_check(_ops(INV + CALL).is_empty(), "設定が切なら false")
	bridge.set_setting(Shaders.SETTING_KEY, true)
	await process_frame
	_check(_ops(INV + CALL).size() == 1 and _recorded("blocked") == 0, "切→入で戻る")
	# 翻訳は1コマ2個まで、起動中 64 個まで。
	await process_frame
	Shaders.restart()
	DirAccess.remove_absolute(STATE)
	var three := ""
	for i in 3:
		three += "--[[shader@t%d:\nvec4 t%d(vec4 pos, vec2 uv) { return vec4(%d.0); }\n]]\n" % [i, i, i]
	for i in 3:
		three += "obj.computeshader('t%d', 'object'); " % i
	_check(_ops(three).size() == 2 and Shaders.counts().compiles == 2, "1コマの翻訳は2個")
	await process_frame
	_check(_ops(three).size() == 3 and Shaders.counts().compiles == 3, "次のコマで残り")
	var made := 0
	for i in 64:
		if i % 2 == 0:
			await process_frame
		made += _ops("--[[shader@n:\nvec4 n(vec4 pos, vec2 uv) { return vec4(%d.5); }\n]]\nobj.computeshader('n', 'object')" % i).size()
	_check(made == 61 and Shaders.counts().compiles == 64, "起動中の翻訳は 64 個まで %d %d" % [made, Shaders.counts().compiles])
	# 1コマの合計（pixelshader と同じ枠）。
	await process_frame
	Shaders.restart()
	DirAccess.remove_absolute(STATE)
	var reads := "--[[shader@r:\nvec4 r(vec4 pos, vec2 uv) { vec4 a = vec4(0.0); for (int i = 0; i < 200; i++) { a += texture(src0, uv); } return a; }\n]]\n" \
		+ "obj.clearbuffer('tmp', 1000, 1000); "
	ops = _ops(reads + "obj.computeshader('r', 'tempbuffer', 'object'); if not obj.computeshader('r', 'tempbuffer', 'object') then obj.draw() end")
	_check(ops.size() == 1, "読みの合計を超えた分は素通し %d" % ops.size())
	await process_frame
	ops = _ops(reads + "obj.pixelshader('r', 'tempbuffer', 'object'); obj.computeshader('r', 'tempbuffer', 'object')")
	_check(ops.size() == 1, "合計は pixelshader と同じ枠 %d" % ops.size())


# 文を動かして、描画リストの "shader" の命令を返す。
func _ops(source: String, options := {}) -> Array:
	var context := {"size": Vector2(100, 100)}
	if not options.is_empty():
		context["options"] = options
	var result := ScriptControl.run(source, ScriptControl.values_of({}, 0.5, 2.0, 1, context))
	_check(str(result.get("problem", "")).is_empty(), "文の誤り: %s" % result.get("problem", ""))
	return (result.get("list", []) as Array).filter(func(op: Dictionary) -> bool: return str(op.op) == "shader")


# 記録のファイルにある数。
func _recorded(key: String) -> int:
	var file := ConfigFile.new()
	if file.load(STATE) != OK:
		return 0
	return (file.get_value("shader", key, []) as Array).size()


func _script(source: String, points: Array) -> Array:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	_show([{"id": "w", "kind": "message_window", "start": 0.0, "end": 2.0, "properties": WINDOW, "attached_effects": [script]}])
	return await _read(points)


func _show(tracks: Array) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _read(points: Array, frames := 3) -> Array:
	for i in frames:
		await process_frame
		await RenderingServer.frame_post_draw
	# 1コマの翻訳は2個までなので、残りが次のコマに回る時は描き直す。
	canvas.seek(0.502)
	for i in frames:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		result.append(image.get_pixelv(Vector2i((transform * point).round())))
	return result


func _empty(c: Color) -> bool:
	return _near(c, background, 2)


func _near(got: Color, expected: Color, tolerance := TOLERANCE) -> bool:
	return absi(got.r8 - expected.r8) <= tolerance and absi(got.g8 - expected.g8) <= tolerance \
		and absi(got.b8 - expected.b8) <= tolerance


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
