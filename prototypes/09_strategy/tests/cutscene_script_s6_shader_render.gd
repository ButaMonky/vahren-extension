# obj.pixelshader（#2673 段階6d）を、実際の画素で確かめる。
# 物は中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓。Canvas と PreviewCanvas の両方で見る。
# 最後に、翻訳の失敗が分かること（試験0）と、上限いっぱいの shader の1コマの時間（合格6）を確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Shaders := preload("res://scripts/strategy/cutscene_script_shader.gd")
const ScriptAudio := preload("res://scripts/strategy/cutscene_script_audio.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")

const TOLERANCE := 4
const STATE := "user://test_s6_shader_render.cfg"
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const SOLID := Color("#e69933")
# 試験で使う定義。
const DEFS := """--[[shader@inv:
vec4 inv(vec4 pos, vec2 uv) { vec4 c = texture(src0, uv); return vec4(vec3(1.0) - c.rgb, c.a); }
]]
--[[shader@mix2:
vec4 mix2(vec4 pos, vec2 uv) { return mix(texture(src0, uv), texture(src1, uv), 0.5); }
]]
--[[shader@konst:
uniform float k;
uniform vec3 base;
uniform vec2 add;
vec4 konst(vec4 pos, vec2 uv) { return vec4(base * k + vec3(add, 0.0), 1.0); }
]]
--[[shader@halfblue:
vec4 halfblue(vec4 pos, vec2 uv) { return vec4(0.0, 0.0, 1.0, 0.5); }
]]
--[[shader@halves:
vec4 halves(vec4 pos, vec2 uv) { return pos.x < target_size.x * 0.5 ? vec4(1.0, 0.0, 0.0, 1.0) : vec4(0.0, 0.0, 1.0, 1.0); }
]]
--[[shader@wide:
vec4 wide(vec4 pos, vec2 uv) { return texture(src0, uv * 2.0 - 0.5); }
]]
--[[shader@copyit:
vec4 copyit(vec4 pos, vec2 uv) { return texture(src0, uv); }
]]
--[[shader@noise:
vec4 noise(vec4 pos, vec2 uv) { float r = texelFetch(src0, ivec2(0, 0), 0).r; return vec4(r, texture(src0, uv).g, 0.0, 1.0); }
]]
--[[shader@broken:
vec4 broken(vec4 pos, vec2 uv) { vec4 c = 1.0; return c; }
]]
--[[pixelshader@hlslonly:
float4 hlslonly() : SV_Target { return 1; }
]]
"""

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	Shaders.state_path = STATE
	DirAccess.remove_absolute(STATE)
	Shaders.restart()
	_probe()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show([])
		background = (await _read([Vector2(1800, 60)]))[0]
		await _cases(label)
		canvas.queue_free()
		await process_frame
	await _timing()
	for script: Script in [Canvas, PreviewCanvas]:
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var label := "再生" if script == Canvas else "下見"
		await _half_alpha(label)
		await _paused(label)
		await _retuned(label)
		await _audio_paused(label)
		await _reseek(label)
		canvas.queue_free()
		await process_frame
	DirAccess.remove_absolute(STATE)
	_finish()


# 試験0：翻訳の失敗は、uniform の一覧に目印が出ないことで分かる。uniform が多すぎる文は検査で断る。
func _probe() -> void:
	var good := Shaders.check("inv", "vec4 inv(vec4 pos, vec2 uv) { return texture(src0, uv); }")
	_check(Shaders.compile(Shaders.build(good)) != null, "試験0 正しい文は翻訳できる")
	var bad := Shaders.check("broken", "vec4 broken(vec4 pos, vec2 uv) { vec4 c = 1.0; return c; }")
	_check(not bad.has("problem") and Shaders.compile(Shaders.build(bad)) == null, "試験0 型の間違いは翻訳の失敗と分かる")
	var many := ""
	for i in 65:
		many += "uniform vec4 u%d;\n" % i
	var over := Shaders.check("m", many + "vec4 m(vec4 pos, vec2 uv) { return u0; }")
	_check(over.has("problem"), "uniform 65 個は断る")
	many = ""
	var sum := "u0"
	for i in 64:
		many += "uniform vec4 u%d;\n" % i
		if i > 0:
			sum += " + u%d" % i
	var full := Shaders.check("m", many + "vec4 m(vec4 pos, vec2 uv) { return " + sum + "; }")
	_check(not full.has("problem") and Shaders.compile(Shaders.build(full)) != null, "uniform 64 個は翻訳できる %s" % full.get("problem", ""))


func _track(source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	# 1つの文の shader@ は8個までなので、使う定義だけを足す。
	var used := ""
	for block: String in DEFS.split("]]\n", false):
		var name := block.get_slice("@", 1).get_slice(":", 0)
		if source.contains("'%s'" % name):
			used += block + "]]\n"
	script.filter_options["スクリプト"] = used + source
	return {"id": "w", "kind": "message_window", "start": 0.0, "end": 2.0, "properties": WINDOW, "attached_effects": [script]}


func _script(source: String, points: Array, frames := 3) -> Array:
	_show([_track(source)])
	return await _read(points, frames)


func _cases(label: String) -> void:
	var centre := Vector2(800, 400)
	var left := Vector2(640, 400)
	var right := Vector2(960, 400)
	var inverted := Color8(25, 102, 204)

	# 64 個の定数がある shader が実際に描ける（GPU 側も通る）。
	var many := "--[[shader@many:\n"
	var sum := "u0"
	for i in 64:
		many += "uniform vec4 u%d;\n" % i
		if i > 0:
			sum += " + u%d" % i
	many += "vec4 many(vec4 pos, vec2 uv) { return vec4((" + sum + ").rgb, 1.0); }\n]]\nlocal t = {}\nfor i = 1, 256 do t[i] = 0 end\n"
	var got: Array = await _script(many + "t[253] = 1; obj.pixelshader('many', 'object', nil, t)", [centre])
	_check(_near(got[0], Color.RED), "%s uniform 64 個の最後の値が届く %s" % [label, got[0].to_html(false)])

	got = await _script("obj.pixelshader('inv', 'object', 'object')", [centre, Vector2(1100, 400)])
	_check(_near(got[0], inverted) and _empty(got[1]), "%s 反転 %s" % [label, got[0].to_html(false)])
	got = await _script("obj.pixelshader('inv', 'object', {'object'}); obj.draw(150, 0)", [Vector2(1100, 400), Vector2(620, 400)])
	_check(_near(got[0], inverted) and _empty(got[1]), "%s 反転して draw %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])

	got = await _script("obj.clearbuffer('tmp', 400, 200, 0x0000ff); obj.pixelshader('mix2', 'object', {'object', 'tempbuffer'})", [centre])
	_check(_near(got[0], Color8(115, 77, 153)), "%s 2枚を混ぜる %s" % [label, got[0].to_html(false)])

	got = await _script("obj.pixelshader('konst', 'object', nil, {0.5, 1, 0, 0, 0, 1})", [centre])
	_check(_near(got[0], Color8(128, 255, 0)), "%s 定数（float・vec3・vec2） %s" % [label, got[0].to_html(false)])

	# blend 4種。結果（不透明度 1 か 0.5）を背景の上に重ねた色で見る。
	var blends := {"copy": Color(0, 0, 1).lerp(background, 0.5), "mask": SOLID.lerp(background, 0.5),
		"draw": SOLID.lerp(Color(0, 0, 1), 0.5), "add": Color8(230, 153, 179)}
	for blend: String in blends:
		got = await _script("obj.pixelshader('halfblue', 'object', nil, {}, '%s')" % blend, [centre])
		_check(_near(got[0], blends[blend]), "%s blend %s %s 期待 %s" % [label, blend, got[0].to_html(false), blends[blend].to_html(false)])

	# sampler 5種：左半分が赤・右半分が青の絵を、外へはみ出して読む（u=0.1 は -0.3、u=0.9 は 1.3）。
	var halves := "obj.clearbuffer('cache:h', 400, 200); obj.pixelshader('halves', 'cache:h'); "
	var expected := {"clamp": [Color.RED, Color.BLUE], "clip": [null, null], "loop": [Color.BLUE, Color.RED],
		"mirror": [Color.RED, Color.BLUE], "dot": [Color.RED, Color.BLUE]}
	for sampler: String in expected:
		got = await _script(halves + "obj.pixelshader('wide', 'object', 'cache:h', {}, 'copy', '%s')" % sampler,
			[Vector2(640, 400), Vector2(960, 400)])
		var want: Array = expected[sampler]
		var ok := _empty(got[0]) and _empty(got[1]) if want[0] == null else _near(got[0], want[0]) and _near(got[1], want[1])
		_check(ok, "%s sampler %s %s %s" % [label, sampler, got[0].to_html(false), got[1].to_html(false)])
	# dot はなめらかにしない（2×1 の絵を引き伸ばす）。
	var two := "obj.clearbuffer('cache:d', 2, 1); obj.pixelshader('halves', 'cache:d'); "
	got = await _script(two + "obj.pixelshader('copyit', 'object', 'cache:d', {}, 'copy', 'dot')", [Vector2(780, 400)])
	_check(_near(got[0], Color.RED), "%s dot は補間しない %s" % [label, got[0].to_html(false)])
	got = await _script(two + "obj.pixelshader('copyit', 'object', 'cache:d')", [Vector2(780, 400)])
	_check(got[0].r8 > 40 and got[0].b8 > 40, "%s clamp は補間する %s" % [label, got[0].to_html(false)])

	# 順番：effect → shader、shader → effect → draw。
	got = await _script("obj.effect('単色化','色',0xff0000,'輝度を保持する',0); obj.pixelshader('inv', 'object', 'object')", [centre])
	_check(_near(got[0], Color.CYAN), "%s effect → shader %s" % [label, got[0].to_html(false)])
	got = await _script("obj.pixelshader('inv', 'object', 'object'); obj.effect('反転','輝度反転',1); obj.draw()", [centre])
	_check(not _near(got[0], inverted, 20) and not _empty(got[0]), "%s shader → effect %s" % [label, got[0].to_html(false)])
	# shader → shader（2回で元に戻る）。
	got = await _script("obj.pixelshader('inv', 'object', 'object'); obj.pixelshader('inv', 'object', 'object')", [centre])
	_check(_near(got[0], SOLID), "%s shader を2回 %s" % [label, got[0].to_html(false)])
	# putpixel → shader：緑に書いた所は反転で紫、ほかは反転した窓の色。
	got = await _script("for x = 0, 19 do for y = 0, 19 do obj.putpixel(x, y, 0x00ff00, 1) end end; obj.pixelshader('inv', 'object', 'object')",
		[Vector2(610, 310), centre])
	_check(_near(got[0], Color.MAGENTA) and _near(got[1], inverted), "%s putpixel → shader %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# shader → getpixel：次のコマから、反転した色が読める。読んだ色で塗って見る。
	var reading := "obj.pixelshader('inv', 'object', 'object'); local c, a = obj.getpixel(10, 10); if a > 0 then obj.clearbuffer('object', c) end"
	_show([_track(reading)])
	await _read([centre])
	for i in 4:
		canvas.seek(0.5 + 0.01 * (i + 1))
		await _read([centre])
	got = await _read([centre])
	_check(_near(got[0], inverted), "%s shader → getpixel %s" % [label, got[0].to_html(false)])

	# 出力が tmp・cache。
	got = await _script("obj.clearbuffer('tmp', 400, 200); obj.pixelshader('inv', 'tempbuffer', 'object'); obj.copybuffer('obj', 'tmp')", [centre])
	_check(_near(got[0], inverted), "%s 出力が tmp %s" % [label, got[0].to_html(false)])
	# random は r だけの乱数の絵。
	got = await _script("obj.pixelshader('noise', 'object', 'random')", [centre, left])
	_check(got[0].g8 <= TOLERANCE and got[0].b8 <= TOLERANCE and got[0].r8 == got[1].r8, "%s random %s" % [label, got[0].to_html(false)])
	# framebuffer への出力は物の上に重ねる。入力に framebuffer を使うと下の絵が読める。
	got = await _script("obj.draw(); obj.pixelshader('konst', 'framebuffer', nil, {1, 0, 1, 0, 0, 0})", [Vector2(100, 100)])
	_check(_near(got[0], Color.GREEN), "%s 出力が framebuffer %s" % [label, got[0].to_html(false)])
	# 下の段に画面いっぱいの青い窓を敷く。
	var plain := background
	var under := {"id": "u", "kind": "message_window", "start": 0.0, "end": 2.0, "properties": WINDOW.duplicate()}
	under.properties["color"] = "#0000ffff"
	under.properties["border_color"] = "#0000ffff"
	under.properties.merge({"x": 0.0, "y": 0.0, "width": 1920.0, "height": 1080.0}, true)
	background = Color.BLUE
	_show([under, _track("obj.pixelshader('inv', 'object', 'framebuffer'); obj.draw()")])
	got = await _read([centre])
	_check(_near(got[0], Color.YELLOW), "%s 入力が framebuffer %s" % [label, got[0].to_html(false)])
	background = plain
	# multiobject の中。
	got = await _script("obj.multiobject(2, function() obj.ox = obj.index * 500; obj.pixelshader('inv', 'object', 'object') end)",
		[centre, Vector2(1300, 400)])
	_check(_near(got[0], inverted) and _near(got[1], inverted), "%s multiobject %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])

	# HLSL だけ・翻訳の失敗・無い名前は false（素通し）で、文の残りは動く。
	for name: String in ["hlslonly", "broken", "nothing", "inv@other"]:
		got = await _script("if obj.pixelshader('%s', 'object', 'object') == false then obj.draw(150, 0) end" % name,
			[Vector2(1100, 400), Vector2(620, 400)])
		_check(_near(got[0], SOLID) and _empty(got[1]), "%s %s は false %s" % [label, name, got[0].to_html(false)])


# 半透明の入力は「色に不透明度を掛けていない値」で渡る（仕様 3.4）：何もしない shader で色が変わらない。
func _half_alpha(label: String) -> void:
	var window := WINDOW.duplicate()
	window.color = "#e6993380"
	window.border_color = "#e6993380"
	var centre := Vector2(800, 400)
	var corner := Vector2(610, 310)
	var call := "obj.pixelshader('copyit', 'object', 'object')"
	var pairs := [["", call], ["", call + " " + call],
		["", "obj.clearbuffer('tmp', 400, 200); obj.pixelshader('copyit', 'tempbuffer', 'object'); obj.copybuffer('obj', 'tmp')"],
		["obj.effect('反転','輝度反転',1)", "obj.effect('反転','輝度反転',1) " + call],
		["for x = 0, 19 do for y = 0, 19 do obj.putpixel(x, y, 0x00ff00, 0.5) end end",
			"for x = 0, 19 do for y = 0, 19 do obj.putpixel(x, y, 0x00ff00, 0.5) end end; " + call]]
	for pair: Array in pairs:
		var shown := []
		for source: String in pair:
			var track := _track(source)
			track.properties = window
			_show([track])
			shown.append(await _read([centre, corner]))
		# putpixel だけの時の地の色は、今の描き方では暗くなる（段階3の別件）。地は何もしない窓と比べる。
		if str(pair[0]).begins_with("for"):
			var plain := _track("")
			plain.properties = window
			_show([plain])
			shown[0][0] = (await _read([centre]))[0]
		for i in 2:
			_check(_near(shown[1][i], shown[0][i]), "%s 半透明 [%s] 点%d %s 期待 %s" % [label, pair[1], i,
				shown[1][i].to_html(false), shown[0][i].to_html(false)])


# 一時停止のまま新しい shader を3つ使う：翻訳は1コマ2個までなので、3つ目は seek しなくても次のコマで掛かる。
func _paused(label: String) -> void:
	Shaders.restart()
	DirAccess.remove_absolute(STATE)
	await process_frame
	var source := ""
	var masks := ["0.0, 1.0, 1.0", "1.0, 0.0, 1.0", "1.0, 1.0, 0.0"]
	for i in 3:
		source += "--[[shader@p%d:\nvec4 p%d(vec4 pos, vec2 uv) { return texture(src0, uv) * vec4(%s, 1.0); }\n]]\n" % [i, i, masks[i]]
	for i in 3:
		source += "obj.pixelshader('p%d', 'object', 'object')\n" % i
	_show([_track(source)])
	_check(not canvas.pixels_settled(), "%s 翻訳待ちの間は落ち着いていない" % label)
	for i in 6:
		await process_frame
		await RenderingServer.frame_post_draw
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var got := root.get_texture().get_image().get_pixelv(Vector2i((transform * Vector2(800, 400)).round()))
	_check(_near(got, Color.BLACK) and Shaders.counts().compiles == 3 and canvas.pixels_settled(),
		"%s 止めたまま3つ目が掛かる %s %s" % [label, got.to_html(false), Shaders.counts()])


# 段階6の仕上げ：時刻で変わる定数だけが変わる時は、描く四角と材質を作り直さず値だけ入れ直す。
func _retuned(label: String) -> void:
	_show([_track("obj.pixelshader('konst', 'object', nil, {obj.time, 1, 0, 0, 0, 0})")])
	var first: Color = (await _read([Vector2(800, 400)]))[0]
	var materials := _shader_materials(canvas)
	canvas.seek(1.0)
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var later := root.get_texture().get_image().get_pixelv(Vector2i((transform * Vector2(800, 400)).round()))
	var again := _shader_materials(canvas)
	_check(_near(first, Color8(128, 0, 0)) and _near(later, Color8(255, 0, 0)),
		"%s 時刻で変わる定数 %s → %s" % [label, first.to_html(false), later.to_html(false)])
	var kept := materials.size() == 1 and again.size() == 1 and is_same(materials[0], again[0])
	_check(kept, "%s 定数だけ変わった時は材質を使い回す %d %d" % [label, materials.size(), again.size()])


# 段階6の仕上げ：止めている下見で getaudio が上限のために次のコマに回した時も、次のコマで採り直して値が出る。
func _audio_paused(label: String) -> void:
	var home := ProjectSettings.globalize_path("user://script-audio-paused-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(home)
	var file := FileAccess.open(home.path_join("song.ogg"), FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes("res://data/games/four_lands_title.ogg"))
	file.close()
	var before := Assets.root
	Assets.root = home
	Assets.clear()
	ScriptAudio._sources.clear()
	ScriptAudio._used.clear()
	ScriptAudio._source_bytes = 0
	ScriptAudio._results.clear()
	await process_frame
	# このコマで読める量を使い切った状態で採る（1回目は 0 になり、次のコマに回る）。
	ScriptAudio._tick()
	ScriptAudio._decoded = ScriptAudio.FRAME_DECODE_FRAMES
	var deferred := ScriptAudio.deferred_count()
	_show([_track("if obj.getaudio(nil, 'song.ogg', 'pcm', 64) > 0 then obj.pixelshader('konst', 'object', nil, {1, 1, 0, 0, 0, 0}) end")])
	_check(ScriptAudio.deferred_count() > deferred, "%s 1回目は次のコマに回る" % label)
	var got := Color.BLACK
	for i in 8:
		await process_frame
		await RenderingServer.frame_post_draw
		var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
		got = root.get_texture().get_image().get_pixelv(Vector2i((transform * Vector2(800, 400)).round()))
		if _near(got, Color.RED):
			break
	_check(_near(got, Color.RED), "%s 止めたまま採り直して getaudio の値が出る %s" % [label, got.to_html(false)])
	Assets.root = before
	Assets.clear()
	DirAccess.remove_absolute(home.path_join("song.ogg"))
	DirAccess.remove_absolute(home)


# 描いている、作品のシェーダーだけの回の材質。
func _shader_materials(node: Node) -> Array:
	var found := []
	for child: Node in node.get_children():
		if child is SubViewport and "_shader_material" in child and child.get("_shader_material") != null:
			found.append(child.get("_shader_material"))
		found.append_array(_shader_materials(child))
	return found


# 合格6：上限いっぱいの shader を 1920×1080 に掛けた時の1コマの時間。
func _timing() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1920, 1080)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	# 重み 4100 程度と、読み 129 回（1コマの合計の上限に近い物）。
	var heavy := {
		"計算の重み": "vec4 h(vec4 pos, vec2 uv) { float a = uv.x; for (int i = 0; i < 256; i++) { a += sin(a) * cos(a) + a * 0.5 - a * 0.25; a += sin(a * 2.0) - a; a *= 0.5; } return vec4(a); }",
		"読み 129 回": "vec4 h(vec4 pos, vec2 uv) { vec4 a = vec4(0.0); for (int i = 0; i < 129; i++) { a += texture(src0, uv); } return a; }"}
	for title: String in heavy:
		var checked := Shaders.check("h", heavy[title])
		if not _check(not checked.has("problem"), "%s %s" % [title, checked.get("problem", "")]):
			continue
		var drawing := ShaderMaterial.new()
		drawing.shader = Shaders.compile(Shaders.build(checked))
		drawing.set_shader_parameter("target_size", Vector2(1920, 1080))
		drawing.set_shader_parameter("src0", Shaders.random_texture())
		var sheet := ColorRect.new()
		sheet.size = Vector2(1920, 1080)
		sheet.material = drawing
		view.add_child(sheet)
		for i in 3:
			await process_frame
			await RenderingServer.frame_post_draw
		view.get_texture().get_image()
		var began := Time.get_ticks_usec()
		for i in 3:
			await process_frame
			await RenderingServer.frame_post_draw
			view.get_texture().get_image()
		print("時間（%s、重み %d・読み %d）: 1コマ %.0f ms（%s）" % [title, int(checked.weight), int(checked.reads),
			(Time.get_ticks_usec() - began) / 3000.0, RenderingServer.get_video_adapter_name()])
		view.remove_child(sheet)
		sheet.queue_free()
	view.queue_free()
	await process_frame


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


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


func _finish() -> void:
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# 止めたまま同じコマに違う時刻を何度 seek しても、前の採時の分は合計に残らない（描くのは最後の1回だけ）。
func _reseek(label: String) -> void:
	var code := "--[[shader@rd:\nvec4 rd(vec4 pos, vec2 uv) { vec4 a = vec4(0.0); for (int i = 0; i < 60; i++) { a += texture(src0, uv); } return vec4(1.0 - a.rgb / 60.0, 1.0); }\n]]\nobj.clearbuffer('tmp', 1920, 1080); obj.pixelshader('rd','tempbuffer','object'); obj.copybuffer('obj','tmp')"
	var track := _track("")
	track.attached_effects[0].filter_options["スクリプト"] = code
	var colors := []
	for count in [1, 4]:
		_show([track])
		for i in 4:
			await process_frame
		for k in count:
			canvas.seek(0.6 + 0.01 * k)
		for i in 4:
			await process_frame
			await RenderingServer.frame_post_draw
		var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
		colors.append(root.get_texture().get_image().get_pixelv(Vector2i((transform * Vector2(800, 400)).round())))
	_check(_near(colors[1], colors[0]) and not _near(colors[0], SOLID, 40),
		"%s：同じコマに4回 seek しても重い shader が掛かる（%s / %s）" % [label, colors[0].to_html(false), colors[1].to_html(false)])
