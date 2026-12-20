# スクリプト制御の multiobject・mes・テキストの <?…?>（#2673 段階2g）を確かめる。
# 画面なし：index・num・getoption・値の復元・描画リスト、本文の <?…?> の置き換えと誤りの扱い。
# 画素：multiobject で並べた図形、AviUtl2 の説明書の「文字を1文字ずつ並べる」型の文。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")

const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}

var passed := 0
var failed := 0
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_pure()
	_text_pure()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _cases(label)
		canvas.queue_free()
		await process_frame
	Assets.clear()
	_finish()


func _lua(source: String) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {})
	return ScriptControl.run(source, values)


# 1：index・num・getoption、終わった後の復元、描画リストの draw の数。
func _pure() -> void:
	var r := _lua("local seen = {}; local multi = true\n"
		+ "obj.ox = 7; obj.multiobject(5, function() seen[#seen + 1] = obj.index; multi = multi and obj.num == 5 and obj.getoption('multi_object') end)\n"
		+ "obj.rx = #seen; obj.ry = seen[5]; obj.rz = multi and 1 or 0; obj.oy = obj.getoption('multi_object') and 1 or 0")
	_check(r.problem == "" and r.rx == 5.0 and r.ry == 4.0 and r.rz == 1.0 and r.oy == 0.0, "index 0〜4・num・getoption %s" % [r])
	_check(r.ox == 7.0, "終わった後に ox が元に戻る %s" % [r])
	r = _lua("obj.multiobject(5, function() obj.ox = obj.index * 10; obj.zoom = 3 end); obj.ry = obj.index; obj.rz = obj.num")
	var draws := 0
	for op: Dictionary in r.list:
		if str(op.op) == "draw":
			draws += 1
	_check(draws == 5 and r.ox == 0.0 and r.zoom == 1.0 and r.ry == 0.0 and r.rz == 1.0 and r.draw_state, "draw が5つ・値が戻る・draw_state %s" % [r])
	# 値が呼んだ時の値で記録される（0、10、20…）。
	var xs := []
	for op: Dictionary in r.list:
		if str(op.op) == "draw":
			xs.append(float(op.d.ox))
	_check(xs == [0.0, 10.0, 20.0, 30.0, 40.0], "各 draw の位置 %s" % [xs])
	# 関数の中で自分で描いたときは足さない。
	r = _lua("obj.multiobject(3, function() obj.draw(obj.index * 5) end)")
	draws = 0
	for op: Dictionary in r.list:
		if str(op.op) == "draw":
			draws += 1
	_check(draws == 3, "自分で描いたら描き足さない %d" % draws)
	# 数は 0〜4096 に収める。0 は何もしない。関数でなければ何もしない。
	r = _lua("obj.multiobject(100000, function() end)")
	_check(r.problem == "" and r.list.size() == 4096, "4096 に収める")
	r = _lua("obj.multiobject(0, function() obj.ox = 5 end); obj.multiobject(3, 7); obj.multiobject(-2, function() end)")
	_check(r.problem == "" and r.list.is_empty() and r.ox == 0.0, "0・負・関数でない %s" % [r])
	# 中の誤りは文の誤りになる。入れ子の multiobject は何もしない。
	r = _lua("obj.multiobject(3, function() error('x') end)")
	_check(r.problem != "", "中の誤り")
	r = _lua("obj.multiobject(2, function() obj.multiobject(3, function() obj.ox = 1 end) end)")
	draws = 0
	for op: Dictionary in r.list:
		if str(op.op) == "draw":
			draws += 1
	_check(r.problem == "" and draws == 2, "入れ子は何もしない %d" % draws)
	# 中で load した物の画像は、呼んだ後に元へ戻る（描画リストの draw の img が違う）。
	r = _lua("obj.multiobject(2, function() obj.load('figure','円',0xffffff,40) end); obj.ox = obj.w")
	var imgs := []
	for op: Dictionary in r.list:
		if str(op.op) == "draw":
			imgs.append(int(op.img))
	_check(imgs.size() == 2 and imgs[0] != imgs[1] and imgs[0] > 0, "各回で違う物の画像を描く %s" % [imgs])
	# multiobject を使わない文は、ふだんの上限（30万命令）で止まる（止まらない文で毎コマ重くならない）。
	r = _lua("local n = 0\nwhile true do n = n + 1 end")
	_check(str(r.get("problem", "")).contains("命令数"), "multiobject の無い止まらない文はふだんの上限で止まる")
	r = _lua("local n = 0\nfor i = 1, 400000 do n = n + 1 end")
	_check(str(r.get("problem", "")).contains("命令数"), "multiobject の無い文は 30万命令を超えると止まる")
	# 重い文：4096 回の multiobject が命令数の上限に収まる。
	r = _lua("obj.multiobject(4096, function() obj.ox = obj.index end)")
	_check(r.problem == "" and r.list.size() == 4096, "4096 回が命令数の上限に収まる %s" % [r.get("problem", "")])
	# string.format の %d に小数が来ても動く（AviUtl の説明書の例）。
	r = _lua("obj.ox = #string.format('%02d:%02d.%02d', 0.5/60, 0.5%60, (0.5*100)%100)")
	_check(r.problem == "" and r.ox == 8.0, "string.format の %%d に小数 %s" % [r])


func _text_values(frame: int = 12) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, float(frame) / 60.0, 2.0, 1, {"options": {"text_object": true}})
	return values


# 3・4：本文の <?…?>。
func _text_pure() -> void:
	var v := _text_values()
	_check(ScriptControl.expand_text("A<?mes(\"B\")?>C", v) == "ABC", "A<?mes(B)?>C")
	_check(ScriptControl.expand_text("<?n=1?><?mes(tostring(n+1))?>", v) == "2", "かたまりの間で変数を共有")
	_check(ScriptControl.expand_text("<?mes(string.format('%d', obj.frame))?>", v) == "12", "obj.frame")
	_check(ScriptControl.expand_text("<?obj.mes('x')?>-<?mes(1)?>", v) == "x-1", "obj.mes・数")
	_check(ScriptControl.expand_text("<?local a = 5?><?mes(a)?>", v) == "5", "local も共有（そのまま並べる）")
	_check(ScriptControl.expand_text("<?return?><?mes('z')?>", v) == "", "return の後は何も出ない")
	_check(ScriptControl.expand_text("a<?x=1?>b", v) == "ab", "mes しないかたまりは消える")
	_check(ScriptControl.expand_text("plain", v) == "plain", "<? が無い本文はそのまま")
	_check(ScriptControl.expand_text("a<?mes('b')", v) == "a<?mes('b')", "?> が無い <? は文字のまま")
	_check(ScriptControl.expand_text("a<?mes('b')?>c<?mes(", v) == "abc<?mes(", "後ろの閉じない <? は文字のまま")
	# 誤り：前の文字は出る。誤りのかたまり以降は空。
	_check(ScriptControl.expand_text("A<?mes('B')?>C<?error('x')?>D<?mes('E')?>F", v) == "ABCDF", "実行時の誤りのかたまり以降は空")
	_check(ScriptControl.expand_text("A<?mes('B')?>C<?mes('Q'?>D<?mes('E')?>F", v) == "ABCDF", "書き方の誤りのかたまり以降は空")
	_check(ScriptControl.expand_text("A<?mes('B') error('x')?>C", v) == "AC", "誤りのかたまりの途中の mes も空")
	# 止まらない文は命令数の上限で止まり、前の文字は出る。
	_check(ScriptControl.expand_text("A<?mes('B')?><?while true do end?>C", v) == "ABC", "無限ループは止まる")
	# 囲い：環境は分離（global の書き込みは使えるが、os.execute などは無い）・mes の合計は 64 KiB まで。
	_check(ScriptControl.expand_text("<?mes(tostring(os))?>", v) == "nil", "os は文から見えない")
	var big := ScriptControl.expand_text("<?for i=1,100 do mes(string.rep('a', 2000)) end?>", v)
	_check(big.length() <= 65536 and big.length() > 60000, "mes の合計は 64 KiB まで %d" % big.length())
	# かたまりは 64 個まで（65 個目以降は文字のまま）。
	var many := ""
	for i in 70:
		many += "<?mes('x')?>"
	var out := ScriptControl.expand_text(many, v)
	_check(out == "x".repeat(64) + "<?mes('x')?>".repeat(6), "かたまり 64 個まで %s" % out.substr(0, 90))
	# 3：テキストの物を採時すると、表示の文字が展開される。
	var shot := {"duration": 2.0, "tracks": [{"id": "t", "kind": "text", "start": 0.0, "end": 2.0,
		"properties": {"text": "A<?mes('B')?>C<?mes(string.format('%d', obj.frame))?>", "reveal_speed": 0.0}}]}
	var frame: Dictionary = Cuts.sample(shot, 0.5).texts[0]
	_check(frame.get("pose", {}).get("text", "") == "ABC30", "採時した表示の文字 %s" % [frame.get("pose", {}).get("text", "")])
	# 誤りでも採時は止まらない。
	shot.tracks[0].properties.text = "X<?error('x')?>Y"
	frame = Cuts.sample(shot, 0.5).texts[0]
	_check(frame.get("pose", {}).get("text", "") == "XY", "誤りでも採時は続く %s" % [frame.get("pose", {}).get("text", "")])
	# スクリプト制御（テキスト以外の物）の mes は何もしない。
	var r := _lua("mes('x'); obj.mes('y'); obj.ox = 1")
	_check(r.problem == "" and r.ox == 1.0, "テキスト以外の mes は何もしない")


func _track(id: String, source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": id, "kind": "message_window", "start": 0.0, "end": 2.0, "properties": WINDOW, "attached_effects": [script]}


func _cases(label: String) -> void:
	# 2：multiobject で 5 つの白い円が 600〜1000 に並ぶ。
	_show([_track("w", "obj.multiobject(5, function() obj.load('figure','円',0xffffff,40); obj.ox = (obj.index-2)*100 end)")])
	var image := await _screenshot()
	for x in [600, 700, 800, 900, 1000]:
		var at := _pixel(image, Vector2(x, 400))
		_check(at.r8 > 240 and at.g8 > 240 and at.b8 > 240, "%s x=%d に白い円" % [label, x])
	# multiobject の後に何もしなくても、元の窓は描かれない（描いた物だけ）。
	_check(_pixel(image, Vector2(620, 480)).r8 < 0xf0, "%s 円の外は白でない" % label)
	# 5：説明書の「個別オブジェクトとして複数描画」の型（文字を1文字ずつ load して横に並べる）。
	var source := "local text = {'あ','い','う','え','お'}\nlocal ox = 0\n" \
		+ "obj.setfont('',48,0,0xffffff)\n" \
		+ "obj.multiobject(#text,function()\n\tobj.load('text',text[obj.index + 1])\n\tobj.ox = ox\n\tox = ox+obj.w\nend)\nobj.ox = 0"
	_show([_track("w", source)])
	image = await _screenshot()
	# 1文字ずつ、測った幅 w の間隔で 800, 800+w, … に並ぶ。各文字の枠の中に白い画素があり、全部の枠の外には無い。
	var size_result := _lua("obj.setfont('',48,0,0xffffff); obj.ox, obj.oy = obj.load('text.layout','あ')")
	var cw: float = size_result.ox
	var ch: float = size_result.oy
	var inside := 0
	for k in 5:
		var cell := Rect2(800.0 + k * cw - cw * 0.5, 400.0 - ch * 0.5 - 2.0, cw, ch + 4.0)
		_check(_count_white(image, cell) > 20, "%s 説明書の型：%d 文字目の白い画素" % [label, k + 1])
		inside += _count_white(image, cell)
	_check(_count_white(image, Rect2(0, 0, 1920, 1080)) == inside, "%s 説明書の型：枠の外に白は無い" % label)
	# テキストの物の画面：<?…?> の文字が描かれる（白い字）。
	var text_track := {"id": "tt", "kind": "text", "start": 0.0, "end": 2.0, "properties": {"text": "<?mes('II')?>",
		"reveal_speed": 0.0, "x": 960.0, "y": 540.0}}
	var shot := {"duration": 2.0, "tracks": [text_track]}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "テキストの作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)
	image = await _screenshot()
	_check(_count_white(image, Rect2(0, 0, 1920, 1080)) > 20, "%s テキストの物の <?mes?> が描かれる" % label)


func _show(tracks: Array) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _screenshot() -> Image:
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _pixel(image: Image, point: Vector2) -> Color:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	return image.get_pixelv(Vector2i((transform * point).round()))


func _count_white(image: Image, rect: Rect2) -> int:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var from := Vector2i((transform * rect.position).floor())
	var to := Vector2i((transform * rect.end).ceil())
	var n := 0
	for y in range(maxi(from.y, 0), mini(to.y, image.get_height())):
		for x in range(maxi(from.x, 0), mini(to.x, image.get_width())):
			var c := image.get_pixel(x, y)
			if c.r8 > 200 and c.g8 > 200 and c.b8 > 200:
				n += 1
	return n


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
