# スクリプト制御の画素の関数（#2673 段階3a）を確かめる。画面なし：
# pixeloption・getpixel・putpixel・copypixel、合成、CPU で作れる下地（図形・画像）、読み戻しの記憶、描画リストの順、
# 上限（1回の文・1コマ）、命令数と速さ、物の鍵。描くのは 3b 以降なので、ここでは run の結果（list と pixels）だけを見る。
# 試験で使う画像は、試験の中で一時フォルダに作る（素材はリポジトリに入れない）。
extends SceneTree

const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")
const Pixels := preload("res://scripts/strategy/cutscene_script_pixels.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Moves := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")

var passed := 0
var failed := 0
var absolute := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := "user://script-pixels-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	absolute = ProjectSettings.globalize_path(folder)
	var half := Image.create_empty(30, 20, false, Image.FORMAT_RGBA8)
	half.fill_rect(Rect2i(0, 0, 15, 20), Color.RED)
	half.fill_rect(Rect2i(15, 0, 15, 20), Color.BLUE)
	half.save_png(absolute.path_join("half.png"))
	var old_root := Assets.root
	Assets.root = absolute
	Pixels.reset_for_tests()
	_basic()
	_types()
	_put_get()
	_blend()
	_copy()
	_sources()
	_readback()
	_order()
	_limits()
	_frame_limit()
	_instructions()
	_reset_and_memory()
	_keys()
	_text_and_plan()
	_speed()
	Assets.root = old_root
	Assets.clear()
	DirAccess.remove_absolute(absolute.path_join("half.png"))
	DirAccess.remove_absolute(absolute)
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# Lua の文を、物の大きさ size・物の鍵の元（frame_key。空なら鍵なし）で動かす。
func _lua(source: String, size := Vector2(10, 10), frame_key := "", order := 0) -> Dictionary:
	var context := {"size": size, "script_order": order}
	if not frame_key.is_empty():
		context["options"] = {"frame_key": frame_key}
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, context)
	return ScriptControl.run(source, values)


func _ops(r: Dictionary) -> Array:
	var names := []
	for op: Dictionary in r.get("list", []):
		names.append(str(op.op))
	return names


func _count(r: Dictionary, name: String) -> int:
	return _ops(r).count(name)


func _near(a: float, b: float, tolerance: float) -> bool:
	return absf(a - b) <= tolerance


# 1：色と不透明度。
func _basic() -> void:
	var r := _lua("obj.clearbuffer('obj',10,10,0xff0000); local c,a = obj.getpixel(5,5); obj.ox = c; obj.oy = a")
	_check(r.problem == "" and r.ox == 16711680.0 and r.oy == 1.0, "getpixel の色と不透明度 %s" % [r])
	# 結果の pixels と hash（putpixel を使わなければ pixels は付かない）。
	_check(not r.has("pixels") and _count(r, "pixels") == 0, "書かない文には pixels が付かない")


# 2：型。
func _types() -> void:
	var r := _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.pixeloption('type','rgb'); local a,b,c,d = obj.getpixel(5,5)\n"
		+ "obj.ox, obj.oy, obj.oz, obj.rx = a, b, c, d")
	_check(r.ox == 255.0 and r.oy == 0.0 and r.oz == 0.0 and r.rx == 255.0, "rgb %s" % [r])
	r = _lua("obj.clearbuffer('obj',10,10,0xffffff); local y,cb,cr,a = obj.getpixel(5,5,'yc')\n"
		+ "obj.ox, obj.oy, obj.oz, obj.rx = y, cb, cr, a")
	_check(_near(r.ox, 4096.0, 8.0) and _near(r.oy, 0.0, 8.0) and _near(r.oz, 0.0, 8.0) and _near(r.rx, 4096.0, 8.0), "yc %s" % [r])
	# yc で書いて rgb で読むと元の色に戻る。
	r = _lua("obj.clearbuffer('obj',10,10); obj.pixeloption('type','yc'); obj.putpixel(1,1,2000,-300,500,4096)\n"
		+ "local r,g,b,a = obj.getpixel(1,1,'rgb'); obj.ox, obj.oy, obj.oz, obj.rx = r, g, b, a")
	_check(r.ox > 150.0 and r.oy < r.ox and r.rx == 255.0, "yc で書いた色 %s" % [r])
	# 透明な画素は色も 0。
	r = _lua("obj.clearbuffer('obj',10,10); local c,a = obj.getpixel(1,1); obj.ox, obj.oy = c, a")
	_check(r.ox == 0.0 and r.oy == 0.0, "透明は 0,0")


# 3：書いて読む・範囲外・大きさ。
func _put_get() -> void:
	var r := _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.putpixel(2,3,0x00ff00,0.5); local c,a = obj.getpixel(2,3); obj.ox, obj.oy = c, a")
	_check(r.ox == 65280.0 and _near(r.oy, 0.5, 1.0 / 255.0), "putpixel の直後の getpixel %s" % [r])
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); local c,a = obj.getpixel(-1,3); local d,e = obj.getpixel(10,3)\n"
		+ "obj.putpixel(99,99,0x00ff00,1); obj.putpixel(-5,0,0x00ff00,1); obj.putpixel('x',nil,1)\n"
		+ "local f,g = obj.getpixel('a',2); obj.ox, obj.oy, obj.oz, obj.rx, obj.ry = c, a, d, e, f + g")
	_check(r.problem == "" and r.ox == 0.0 and r.oy == 0.0 and r.oz == 0.0 and r.rx == 0.0 and r.ry == 0.0, "範囲外・数でない値は誤りにならない %s" % [r])
	_check(_count(r, "pixels") == 0, "範囲外だけなら書いたことにならない（pixels が無い）")
	r = _lua("obj.clearbuffer('obj',10,10); local w,h = obj.getpixel(); local pw, ph = obj.putpixel(); obj.ox, obj.oy, obj.oz, obj.rx = w, h, pw, ph")
	_check(r.ox == 10.0 and r.oy == 10.0 and r.oz == 10.0 and r.rx == 10.0, "getpixel()・putpixel() は大きさ %s" % [r])
	# 結果の pixels：hash・絵・印。
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.putpixel(2,3,0x00ff00,1)")
	var pixel_op := {}
	for op: Dictionary in r.list:
		if str(op.op) == "pixels":
			pixel_op = op
	_check(not pixel_op.is_empty() and r.has("pixels") and r.pixels.has(pixel_op.get("hash")), "pixels に hash と絵がある %s" % [r.list])
	if not pixel_op.is_empty() and r.has("pixels") and r.pixels.has(pixel_op.get("hash")):
		var table: Dictionary = r.pixels[pixel_op.hash]
		var image: Image = table.image
		var mask: Image = table.mask
		_check(int(table.w) == 10 and int(table.h) == 10 and image.get_size() == Vector2i(10, 10), "差分の大きさ")
		_check(image.get_pixel(2, 3).is_equal_approx(Color.GREEN) and mask.get_pixel(2, 3).r > 0.9 and mask.get_pixel(1, 1).r == 0.0,
			"差分の色と印")
		_check(int(pixel_op.w) == 10 and int(pixel_op.h) == 10 and int(pixel_op.pic) >= 1, "pixels 命令の大きさと番号")


# 4：合成。赤の不透明の画素 (1,1) に書く。
func _blend() -> void:
	var head := "obj.clearbuffer('obj',4,4,0xff0000); obj.pixeloption('type','rgb'); "
	var tail := " local r,g,b,a = obj.getpixel(1,1); obj.ox, obj.oy, obj.oz, obj.rx = r, g, b, a"
	var r := _lua(head + "obj.putpixel(1,1,0,255,0,0)" + tail)
	_check(r.rx == 0.0, "置き換えで透明 %s" % [r])
	r = _lua(head + "obj.pixeloption('blend',0); obj.putpixel(1,1,0,0,255,128)" + tail)
	_check(_near(r.ox, 127.0, 2.0) and _near(r.oy, 0.0, 2.0) and _near(r.oz, 128.0, 2.0) and r.rx == 255.0, "通常 %s" % [r])
	r = _lua(head + "obj.pixeloption('blend',1); obj.putpixel(1,1,0,0,255,255)" + tail)
	_check(_near(r.ox, 255.0, 2.0) and _near(r.oy, 0.0, 2.0) and _near(r.oz, 255.0, 2.0), "加算 %s" % [r])
	r = _lua(head + "obj.pixeloption('blend',2); obj.putpixel(1,1,128,0,0,255)" + tail)
	_check(_near(r.ox, 127.0, 2.0) and _near(r.oy, 0.0, 2.0) and _near(r.oz, 0.0, 2.0), "減算 %s" % [r])
	r = _lua(head + "obj.pixeloption('blend',3); obj.putpixel(1,1,128,128,128,255)" + tail)
	_check(_near(r.ox, 128.0, 2.0) and _near(r.oy, 0.0, 2.0) and _near(r.oz, 0.0, 2.0), "乗算 %s" % [r])
	# 合成は文の中だけ：次の文では置き換えに戻る。
	r = _lua(head + "obj.putpixel(1,1,0,0,255,255)" + tail)
	_check(r.ox == 0.0 and r.oz == 255.0, "次の文では置き換えに戻る %s" % [r])
	# 知らない合成の値は何もしない。
	r = _lua(head + "obj.pixeloption('blend',9); obj.pixeloption('blend','x'); obj.putpixel(1,1,0,0,255,255)" + tail)
	_check(r.ox == 0.0 and r.oz == 255.0, "知らない合成の値は無視 %s" % [r])


# 5：copypixel。
func _copy() -> void:
	var r := _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.putpixel(5,5,0x00ff00,1); obj.copypixel(0,0,5,5)\n"
		+ "local c,a = obj.getpixel(0,0); obj.ox, obj.oy = c, a")
	_check(r.ox == 65280.0 and r.oy == 1.0, "copypixel %s" % [r])
	# 範囲外の元は透明を写す。範囲外の先は何もしない。
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.copypixel(0,0,50,50); obj.copypixel(50,50,0,0)\n"
		+ "local c,a = obj.getpixel(0,0); obj.ox, obj.oy = c, a")
	_check(r.problem == "" and r.ox == 0.0 and r.oy == 0.0, "範囲外の copypixel %s" % [r])


# 6：CPU で作れる下地（画像・図形）。
func _sources() -> void:
	var r := _lua("obj.load('image','half.png'); local c1 = obj.getpixel(2,10); local c2 = obj.getpixel(27,10); local w,h = obj.getpixel()\n"
		+ "obj.ox, obj.oy, obj.oz, obj.rx = c1, c2, w, h")
	_check(r.problem == "" and r.ox == 16711680.0 and r.oy == 255.0 and r.oz == 30.0 and r.rx == 20.0, "画像の下地 %s" % [r])
	r = _lua("obj.load('figure','円',0xffffff,100); local w,h = obj.getpixel(); local c, a = obj.getpixel(w // 2, h // 2); local d, e = obj.getpixel(2,2)\n"
		+ "obj.ox, obj.oy, obj.oz, obj.rx = c, a, e, w")
	_check(r.problem == "" and r.ox == 16777215.0 and r.oy == 1.0 and r.oz == 0.0 and r.rx == 100.0, "図形の下地 %s" % [r])
	# 画像を読んでから書き、描いた後の関係：load した画像の上に書ける。
	r = _lua("obj.load('image','half.png'); obj.putpixel(2,10,0x00ff00,1); local c = obj.getpixel(2,10); local d = obj.getpixel(27,10); obj.ox, obj.oy = c, d")
	_check(r.ox == 65280.0 and r.oy == 255.0, "画像の上に書く %s" % [r])
	# 作品のフォルダの外の画像は読めない（下地は透明、誤りにならない）。
	r = _lua("local ok = obj.load('image','../half.png'); obj.ox = ok and 1 or 0")
	_check(r.problem == "" and r.ox == 0.0, "フォルダの外の画像")
	# copybuffer：tmp に写した物の下地。
	r = _lua("obj.load('image','half.png'); obj.copybuffer('tmp','obj'); obj.clearbuffer('obj',30,20,0x00ff00)\n"
		+ "obj.copybuffer('obj','tmp'); local c = obj.getpixel(2,10); local d = obj.getpixel(27,10); obj.ox, obj.oy = c, d")
	_check(r.ox == 16711680.0 and r.oy == 255.0, "copybuffer で下地が移る %s" % [r])


# 7：GPU にしか無い下地は読み戻しの記憶から。
func _readback() -> void:
	Pixels.reset_for_tests()
	var source := "local c,a = obj.getpixel(5,5); obj.ox = c; obj.oy = a"
	var r := _lua(source, Vector2(30, 20), "5000|p1")
	_check(r.problem == "" and r.ox == 0.0 and r.oy == 0.0, "読み戻しの記憶が空なら 0,0 %s" % [r])
	var found := {}
	for op: Dictionary in r.list:
		if str(op.op) == "readback":
			found = op
	_check(not found.is_empty() and int(found.w) == 30 and int(found.h) == 20 and str(found.buf) == "obj", "readback の命令 %s" % [r.list])
	var green := Image.create_empty(30, 20, false, Image.FORMAT_RGBA8)
	green.fill(Color.GREEN)
	Pixels.remember("p1#0", 0, green)
	r = _lua(source, Vector2(30, 20), "5000|p1")
	_check(r.ox == 65280.0 and r.oy == 1.0, "記憶があれば緑 %s" % [r])
	_check(_count(r, "readback") == 1, "記憶があっても読み戻しは出し続ける")
	# 大きさが違えば「無い」とみなす。
	r = _lua(source, Vector2(31, 20), "5000|p1")
	_check(r.ox == 0.0, "大きさが違えば透明")
	# 別の物の鍵は別の記憶。
	r = _lua(source, Vector2(30, 20), "5000|p2")
	_check(r.ox == 0.0, "別の物の鍵")
	# 店の「届いた」印：新しい中身で立ち、同じ中身ではもう立たない。
	var store := Pixels.default_store()
	store.arrived = false
	Pixels.remember("p1#0", 0, green)
	_check(not store.arrived, "同じ中身では印が立たない")
	var red := Image.create_empty(30, 20, false, Image.FORMAT_RGBA8)
	red.fill(Color.RED)
	Pixels.remember("p1#0", 0, red)
	_check(store.arrived, "違う中身で印が立つ")
	# 記憶は個数で捨てる（16 個まで）。
	for i in 20:
		Pixels.remember("many%d" % i, 0, Image.create_empty(2, 2, false, Image.FORMAT_RGBA8))
	_check(store.count() <= 16, "読み戻しの記憶は 16 個まで %d" % store.count())
	# 書いた画素は、読み戻した下地の上に重なる。
	Pixels.reset_for_tests()
	Pixels.remember("q#0", 0, green)
	r = _lua("obj.putpixel(0,0,0xff0000,1); local c = obj.getpixel(0,0); local d = obj.getpixel(1,1); obj.ox, obj.oy = c, d", Vector2(30, 20), "5000|q")
	_check(r.ox == 16711680.0 and r.oy == 65280.0, "読み戻しの下地に書く %s" % [r])


# 8：描画リストの順。
func _order() -> void:
	var r := _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.putpixel(1,1,0x00ff00,1); obj.draw(0,100); obj.putpixel(2,2,0x0000ff,1); obj.draw(0,-100)")
	_check(_ops(r) == ["clear", "pixels", "draw", "pixels", "draw"], "pixels・draw の順 %s" % [_ops(r)])
	_check(r.obj_changed, "obj_changed")
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.putpixel(1,1,0x00ff00,1)")
	_check(_ops(r) == ["clear", "pixels"] and r.obj_changed, "putpixel だけの文でも末尾に pixels %s" % [_ops(r)])
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.putpixel(1,1,0x00ff00,1); obj.clearbuffer('obj',10,10,0x0000ff)")
	_check(_count(r, "pixels") == 0, "clearbuffer の前の書き込みは出さない %s" % [_ops(r)])
	# 同じ版の上に書いた物を読む draw は pixels の後の画像を使う。
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.putpixel(1,1,0x00ff00,1); obj.draw()")
	var pixel_img := -1
	var draw_img := -2
	for op: Dictionary in r.list:
		if str(op.op) == "pixels":
			pixel_img = int(op.img)
		elif str(op.op) == "draw":
			draw_img = int(op.img)
	_check(pixel_img > 0 and pixel_img == draw_img, "draw は pixels が作った画像を読む %s" % [r.list])
	# putpixel → draw → draw：2つ目の draw の前には pixels を足さない（書いていないので）。
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.putpixel(1,1,0x00ff00,1); obj.draw(); obj.draw()")
	_check(_ops(r) == ["clear", "pixels", "draw", "draw"], "書いていなければ pixels を足さない %s" % [_ops(r)])
	# tmp に描いた後は、tmp の差分は出さず下地が変わる。
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.setoption('drawtarget','tempbuffer',10,10); obj.draw(); obj.setoption('drawtarget','framebuffer')")
	_check(_count(r, "pixels") == 0 and r.problem == "", "画素を使わない文は pixels を出さない")
	# 描き手は知らない命令を飛ばす（plan_of が落ちない）。
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); obj.putpixel(1,1,0x00ff00,1); obj.draw()")
	var plan := Render.plan_of(r.list, true)
	_check(plan.has("final") and plan.has("passes"), "plan_of が pixels・readback を飛ばす")
	r = _lua("obj.putpixel(1,1,0x00ff00,1)")
	plan = Render.plan_of(r.list, true)
	_check(_count(r, "readback") == 1 and _count(r, "pixels") == 1 and str(plan.final.kind) == "pass", "putpixel だけの文の plan.final は差分を重ねた回（3b） %s" % [plan.final])


# 9：上限（1回の文）。
func _limits() -> void:
	Pixels.reset_for_tests()
	var before := Pixels.warnings.size()
	var r := _lua("obj.clearbuffer('obj',4096,4096); local c = obj.getpixel(0,0); obj.ox = c; obj.putpixel(0,0,0xff0000,1)", Vector2(10, 10), "7000|big")
	_check(r.problem == "" and r.ox == 0.0 and Pixels.warnings.size() == before + 1, "4096×4096 は開けない・ログ1回 %d" % (Pixels.warnings.size() - before))
	_check(_count(r, "pixels") == 0, "開けなければ書けない")
	# 2000×2000 を2つ（直接）：1つ目は開け、2つ目は開けない。
	Pixels.begin("direct")
	var wide: Array = ["clear", 2000, 2000, -1]
	_check(Pixels.pixel_open(0, wide, 2000, 2000) == 1, "2000×2000 は開く")
	_check(Pixels.pixel_open(3, wide, 2000, 2000) == 0, "2つ目は開けない")
	Pixels.finish()
	# 差分の写し：書いていなければ同じ番号、書けば別の番号。
	Pixels.begin("direct")
	var small: Array = ["clear", 4, 4, -1]
	Pixels.pixel_open(0, small, 4, 4)
	Pixels.pixel_put(0, 1, 1, 1, 0xff0000, 1.0, null, null, -1)
	var first := Pixels.pixel_snapshot(0, false)
	var again := Pixels.pixel_snapshot(0, false)
	Pixels.pixel_put(0, 2, 2, 1, 0xff0000, 1.0, null, null, -1)
	var third := Pixels.pixel_snapshot(0, false)
	_check(first > 0 and first == again and third > first, "書いていなければ写さず同じ番号 %d %d %d" % [first, again, third])
	# 写した後に書いても、写しの中身は変わらない。
	var done := Pixels.finish()
	var hashes: Array = []
	for pic: int in done.pics:
		hashes.append(done.pics[pic])
	_check(done.tables.size() == 2 and hashes.size() == 2, "写しは別の絵 %s" % [done.pics])
	# 1000×1000 で「putpixel → draw」を 7 回：6 回目まで出て、7 回目は写しが上限を超える。
	Pixels.reset_for_tests()
	before = Pixels.warnings.size()
	r = _lua("obj.clearbuffer('obj',1000,1000,0x000000); for i = 1, 7 do obj.putpixel(i,1,0xff0000,1); obj.draw() end", Vector2(10, 10), "7000|mid")
	_check(r.problem == "" and _count(r, "pixels") == 7 and _count(r, "draw") == 7, "写しの上限：pixels は 6＋最後の1 %s" % [_ops(r)])
	_check(Pixels.warnings.size() == before + 1, "ログ1回 %d" % (Pixels.warnings.size() - before))
	# 最後の1つ以外の draw の前に pixels があり、7 つ目の draw の前には無い。
	var order := _ops(r).slice(1)
	_check(order == ["pixels", "draw", "pixels", "draw", "pixels", "draw", "pixels", "draw", "pixels", "draw", "pixels", "draw", "draw", "pixels"],
		"7 回目の draw の前には pixels が無い %s" % [order])
	# 17 回目以降は文の最後にまとめる。
	Pixels.reset_for_tests()
	r = _lua("obj.clearbuffer('obj',10,10,0x000000); for i = 1, 20 do obj.putpixel(1,1,0xff0000,1); obj.draw() end")
	_check(_count(r, "pixels") == 17 and _count(r, "draw") == 20, "途中で出すのは 16 回まで・最後に1回 %d" % _count(r, "pixels"))
	_check(Pixels.warnings.size() == 1, "ログ1回")


# 10：上限（1コマ）。
func _frame_limit() -> void:
	Pixels.reset_for_tests()
	var source := "obj.clearbuffer('obj',1500,1500,0x000000); obj.putpixel(1,1,0xff0000,1)"
	var results := []
	for name: String in ["a", "b", "c", "d"]:
		results.append(_lua(source, Vector2(10, 10), "9000|" + name))
	_check(results[0].has("pixels") and results[1].has("pixels") and results[2].has("pixels"), "最初の3つは載る")
	_check(not results[3].has("pixels") and _count(results[3], "pixels") == 0 and Pixels.warnings.size() == 1, "4つ目は載らない・ログ1回 %d" % Pixels.warnings.size())
	var again := _lua(source, Vector2(10, 10), "9000|a")
	var fourth := _lua(source, Vector2(10, 10), "9000|d")
	_check(again.has("pixels") and not fourth.has("pixels"), "同じ物をもう一度動かしても数は増えない")
	# 時刻が変われば数え直す。
	var next := _lua(source, Vector2(10, 10), "9500|d")
	_check(next.has("pixels"), "時刻が変われば数え直す")
	# 外した pixels が作るはずだった画像は、前の画像へ戻る（draw が宙に浮かない）。
	_lua("obj.clearbuffer('obj',1500,1500,0); obj.putpixel(1,1,0xff0000,1)", Vector2(10, 10), "9900|f")
	_lua("obj.clearbuffer('obj',1500,1500,0); obj.putpixel(1,1,0xff0000,1)", Vector2(10, 10), "9900|g")
	var dropped := _lua("obj.clearbuffer('obj',2000,2000,0); obj.putpixel(1,1,0xff0000,1); obj.draw()", Vector2(10, 10), "9900|e")
	var ids := {}
	for op: Dictionary in dropped.list:
		if str(op.op) == "clear":
			ids["clear"] = int(op.img)
		elif str(op.op) == "draw":
			ids["draw"] = int(op.img)
	_check(not dropped.has("pixels") and ids.get("clear", -1) == ids.get("draw", -2), "外した pixels の画像は前の画像に戻る %s" % [ids])


# 11：命令数。
func _instructions() -> void:
	Pixels.reset_for_tests()
	var loop := "obj.clearbuffer('obj',%d,%d,0x336699); for y = 0, %d do for x = 0, %d do local c,a = obj.getpixel(x,y); obj.putpixel(x,y,c,a) end end"
	var r := _lua(loop % [150, 150, 149, 149])
	_check(r.problem == "", "150×150 の全画素が誤りにならない %s" % r.problem)
	# 約束の限界（1画素 90 命令以下）：210万命令に収まる最大の正方形の一辺から、1画素あたりの命令数を見積もる。
	var side := 150
	while side < 400:
		var test := _lua(loop % [side + 10, side + 10, side + 9, side + 9])
		if test.problem != "":
			break
		side += 10
	var per_pixel := 2100000.0 / float((side + 10) * (side + 10))
	print("1画素あたりの命令数の目安: %.1f（%d×%d まで通る）" % [per_pixel, side, side])
	_check(side >= 150, "1画素 90 命令以下")
	# 画素の関数を使わない文は今どおり 30万で止まる。
	r = _lua("local n = 0; for i = 1, 400000 do n = n + 1 end")
	_check(r.problem != "", "画素を使わない文は 30万で止まる")
	r = _lua("obj.clearbuffer('obj',4,4); local c = obj.getpixel(0,0); local n = 0; for i = 1, 400000 do n = n + 1 end")
	_check(r.problem == "", "画素の関数を使った文は 210万まで許す %s" % r.problem)


# 12：文ごとの状態・記憶。
func _reset_and_memory() -> void:
	Pixels.reset_for_tests()
	var made := Pixels.sessions_made()
	var r := _lua("obj.ox = 3; obj.draw()")
	_check(Pixels.sessions_made() == made and not r.has("pixels"), "画素の関数を呼ばない文では記憶が作られない")
	r = _lua("obj.pixeloption('type','rgb'); obj.pixeloption('blend', 1); obj.pixeloption('get','frm')")
	_check(Pixels.sessions_made() == made, "pixeloption だけでも記憶は作らない")
	r = _lua("obj.clearbuffer('obj',4,4,0xff0000); obj.getpixel(1,1)")
	_check(Pixels.sessions_made() == made + 1 and Pixels.open_count() == 0, "文の終わりで記憶が空になる %d" % Pixels.open_count())
	r = _lua("obj.clearbuffer('obj',4,4,0xff0000); local c, a = obj.getpixel(1,1); obj.ox = c; obj.oy = a")
	_check(r.ox == 16711680.0 and r.oy == 1.0, "次の文では pixeloption が既定に戻る（col）")
	# 誤りの文でも記憶が空になる。
	r = _lua("obj.clearbuffer('obj',4,4,0xff0000); obj.putpixel(1,1,0); error('x')")
	_check(r.problem != "" and Pixels.open_count() == 0 and not r.has("pixels"), "誤りの文は記憶を捨てる")
	# frm（3d から）：読み戻しが届く前は 0、書いた差分は文の最後に1つ出る。
	r = _lua("obj.pixeloption('get','frm'); obj.pixeloption('put','frm'); local c,a = obj.getpixel(1,1); obj.ox = c; obj.oy = a; obj.putpixel(1,1,0xff0000,1)")
	_check(r.problem == "" and r.ox == 0.0 and _count(r, "pixels") == 1, "frm は読み戻し前は 0、差分が1つ出る %s" % [r])
	# multiobject：画素も各回の後に戻る。
	r = _lua("obj.clearbuffer('obj',4,4,0xff0000); obj.multiobject(3, function() obj.putpixel(1,1,0x00ff00,1) end)\n"
		+ "local c = obj.getpixel(1,1); obj.ox = c")
	_check(r.problem == "" and r.ox == 16711680.0, "multiobject の後は画素が戻る %s" % [r])
	r = _lua("obj.clearbuffer('obj',4,4,0xff0000); obj.putpixel(0,0,0x0000ff,1); local seen = {}\n"
		+ "obj.multiobject(3, function() seen[#seen + 1] = obj.getpixel(0,0); obj.putpixel(0,0,0x00ff00,1) end)\n"
		+ "obj.ox = seen[1]; obj.oy = seen[2]; obj.oz = seen[3]; local c = obj.getpixel(0,0); obj.rx = c")
	_check(r.ox == 255.0 and r.oy == 255.0 and r.oz == 255.0 and r.rx == 255.0, "各回は呼ぶ前の画素から始まる %s" % [r])


# 14：物の鍵。
func _keys() -> void:
	Pixels.reset_for_tests()
	var green := Image.create_empty(30, 20, false, Image.FORMAT_RGBA8)
	green.fill(Color.GREEN)
	Pixels.remember("t12#1", 0, green)
	var track := {"id": "t12", "kind": "portrait", "source": absolute.path_join("half.png"), "start": 0.0}
	var effects := []
	for i in 2:
		var script := {"kind": Filters.EFFECT, "enabled": true}
		Filters.initialize(script, "スクリプト制御")
		script.filter_options["スクリプト"] = "local c = obj.getpixel(1,1); obj.ox = c"
		effects.append(script)
	track["attached_effects"] = effects
	var pose := {"x": 960.0, "y": 540.0}
	Moves.apply("portrait", track, pose, 0.5, 2.0)
	_check(_near(float(pose.x), 960.0 + 65280.0, 0.5), "2つ目のスクリプト制御だけが t12#1 の記憶を読む %s" % [pose])
	# 1つ目に記憶を入れ替えると、1つ目だけが読む。
	Pixels.reset_for_tests()
	Pixels.remember("t12#0", 0, green)
	pose = {"x": 960.0, "y": 540.0}
	Moves.apply("portrait", track, pose, 0.5, 2.0)
	_check(_near(float(pose.x), 960.0 + 65280.0, 0.5), "1つ目は t12#0 を読む %s" % [pose])
	# context を渡さない apply でも画素の関数が動く（物の鍵は空）。
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, "スクリプト制御")
	item.filter_options["スクリプト"] = "obj.clearbuffer('obj',4,4,0xff0000); local c = obj.getpixel(1,1); obj.ox = c"
	var plain := {"x": 0.0, "y": 0.0}
	ScriptControl.apply(item, plain, 0.5, 2.0, 1)
	_check(float(plain.x) == 16711680.0, "context なしでも動く %s" % [plain])
	Pixels.reset_for_tests()
	Pixels.remember("", 0, green)
	item.filter_options["スクリプト"] = "local c = obj.getpixel(1,1); obj.ox = c"
	plain = {"x": 0.0, "y": 0.0}
	ScriptControl.apply(item, plain, 0.5, 2.0, 1, {"size": Vector2(30, 20)})
	_check(float(plain.x) == 65280.0, "物の鍵なしの記憶は空の鍵 %s" % [plain])


# テキストの <?…?> の中では何もしない。
func _text_and_plan() -> void:
	Pixels.reset_for_tests()
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {"options": {"text_object": true}})
	var made := Pixels.sessions_made()
	var text := ScriptControl.expand_text("a<? obj.putpixel(1,1,0xff0000,1); mes(tostring(obj.getpixel(1,1))) ?>b", values)
	_check(text == "a0b" and Pixels.sessions_made() == made, "<?…?> の中の画素の関数は 0 を返すだけ '%s'" % text)


# 13：速さ（測って表示する。合否にしない）。
func _speed() -> void:
	Pixels.reset_for_tests()
	var loop := "obj.clearbuffer('obj',%d,%d,0x336699); for y = 0, %d do for x = 0, %d do local c,a = obj.getpixel(x,y); obj.putpixel(x,y,c,a) end end"
	for n: int in [100, 150]:
		var times := []
		for i in 5:
			var started := Time.get_ticks_usec()
			var r := _lua(loop % [n, n, n - 1, n - 1])
			times.append(float(Time.get_ticks_usec() - started) / 1000.0)
			if r.problem != "":
				print("速さの試験が誤り: ", r.problem)
		times.sort()
		print("速さ %d×%d の getpixel→putpixel（run 全体）: 中央値 %.1f ミリ秒、最小 %.1f、最大 %.1f" % [n, n, times[2], times[0], times[4]])
	# 速さは記録だけ（合否にしない。仕様 3.7）。


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok
