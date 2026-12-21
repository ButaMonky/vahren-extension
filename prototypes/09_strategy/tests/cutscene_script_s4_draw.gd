# スクリプト制御の途中の effect を、描き手が効果の鎖で掛ける（#2673 段階4d）を、実際の画素で確かめる。
# 順番・load→effect→draw・ぼかし・仮想バッファ・時間で動く効果・子画面の数・付け替え・重さの上限・回が減る書き換え・途中の effect が effects に入らないこと。
# 物は中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓。Canvas と PreviewCanvas の両方で見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")
const Effects := preload("res://scripts/strategy/cutscene_script_effects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")

const TOLERANCE := 3
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const SOLID := Color("#e69933")

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_screenless()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show([])
		background = (await _read([Vector2(1800, 60)]))[0]
		await _cases(label)
		_show([])
		await _read([])
		_check(Render.effect_chain_count() == 0, "%s 全部消すと鎖が 0 %d" % [label, Render.effect_chain_count()])
		canvas.queue_free()
		await process_frame
	_finish()


func _track(id: String, source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": id, "kind": "message_window", "start": 0.0, "end": 2.0, "properties": WINDOW, "attached_effects": [script]}


func _window(source: String) -> Dictionary:
	return _track("w", source)


# 画面なしで見られる所（11・12）。
func _screenless() -> void:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {"size": Vector2(400, 200)})
	var r := ScriptControl.run("obj.draw(); obj.effect('ぼかし','範囲',12); obj.draw()", values)
	_check(ScriptControl._list(r.get("effects", [])).is_empty(), "試験12 途中の effect は effects に入らない（effects が空）")
	# 11：合計の重さ。1回は上限の中でも、何回も掛けると合計が上限を超えて、素通しになる。
	var item := Effects.item_of(["ぼかし", "範囲", 1])
	var stages := Effects.stage_count(item)
	var side := int(sqrt(16777216.0 / float(stages + 1) * 0.8))
	values = ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {"size": Vector2(400, 200)})
	var source := "obj.clearbuffer('obj',%d,%d,0xffffff); obj.effect('ぼかし','範囲',1); obj.effect('ぼかし','範囲',1); obj.effect('ぼかし','範囲',1); obj.ox = obj.w" % [side, side]
	r = ScriptControl.run(source, values)
	var effects := 0
	for op: Dictionary in r.list:
		if str(op.op) == "effect":
			effects += 1
	_check(r.problem == "" and effects == 3 and float(r.ox) >= side + 6, "試験11 Lua は3回とも受け付け、obj.w は広がったまま %d %s" % [effects, r.get("ox")])
	var plan := Render.plan_of(r.list, true)
	var weights := 0
	for built: Dictionary in plan.passes:
		if built.has("effect"):
			weights += 1
	_check(weights < 3 and weights >= 1 and plan.warnings.size() >= 1, "試験11 超えた回から素通し（効果の回 %d、警告 %d）" % [weights, plan.warnings.size()])


func _cases(label: String) -> void:
	var red := Color.RED
	var white := Color.WHITE
	var green := Color(0, 1, 0)
	# 1：順番。
	_show([_window("obj.draw(-150,0); obj.effect('単色化','色',0xff0000,'輝度を保持する',0); obj.draw(150,0)")])
	var got: Array = await _read([Vector2(600, 400), Vector2(1000, 400)])
	_check(_near(got[0], SOLID) and _near(got[1], red), "%s 1 draw→effect→draw は後だけ赤 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 2：load → effect → draw。
	_show([_window("obj.load('figure','円',0xffffff,100); obj.effect('縁取り','サイズ',10,'縁色',0x00ff00); obj.draw()")])
	got = await _read([Vector2(800, 400), Vector2(855, 400), Vector2(875, 400)])
	_check(_near(got[0], white) and _near(got[1], green) and _empty(got[2]), "%s 2 縁取り %s %s %s" % [label, got[0].to_html(false), got[1].to_html(false), got[2].to_html(false)])
	# 3：ぼかし。
	_show([_window("obj.load('figure','四角形',0xffffff,100); obj.effect('ぼかし','範囲',20); obj.draw()")])
	got = await _read([Vector2(800, 400), Vector2(860, 400), Vector2(880, 400)])
	_check(_near(got[0], white) and not _near(got[1], background, 0) and not _near(got[1], white) and _empty(got[2]), "%s 3 ぼかし %s %s %s" % [label, got[0].to_html(false), got[1].to_html(false), got[2].to_html(false)])
	_show([_window("obj.load('figure','四角形',0xffffff,100); obj.draw()")])
	got = await _read([Vector2(860, 400)])
	_check(_empty(got[0]), "%s 3 効果なしなら (860,400) は空" % label)
	# 4：draw の無い文。
	_show([_window("obj.load('figure','四角形',0xffffff,100); obj.effect('単色化','色',0x0000ff,'輝度を保持する',0)")])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], Color(0, 0, 1)), "%s 4 draw の無い文でも青 %s" % [label, got[0].to_html(false)])
	# 5：仮想バッファ。
	_show([_window("obj.setoption('drawtarget','tempbuffer',200,200); obj.load('figure','四角形',0xffffff,50); obj.draw(); obj.load('tempbuffer'); obj.effect('単色化','色',0x0000ff,'輝度を保持する',0); obj.setoption('drawtarget','framebuffer'); obj.draw()")])
	got = await _read([Vector2(800, 400), Vector2(860, 400)])
	_check(_near(got[0], Color(0, 0, 1)) and _empty(got[1]), "%s 5 仮想バッファ %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 6：前置きの後に draw（4b の試験15 と同じ）。
	_show([_window("obj.effect('単色化','色',0xff0000,'輝度を保持する',0); obj.draw(-100,0)")])
	got = await _read([Vector2(700, 400), Vector2(1000, 400)])
	_check(_near(got[0], red) and _empty(got[1]), "%s 6 前置き %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 7：時間で動く効果と、動かない効果。
	var noise := "obj.load('figure','四角形',0xffffff,100); obj.effect('ノイズ','強さ',100,'変化速度',400,'周期X',20,'周期Y',20); obj.draw()"
	_show([_window(noise)])
	var points := [Vector2(780, 380), Vector2(820, 380), Vector2(780, 420), Vector2(820, 420), Vector2(800, 400)]
	canvas.seek(0.3, true)
	var first: Array = await _read(points)
	canvas.seek(1.7, true)
	var second: Array = await _read(points)
	var differ := false
	for k in points.size():
		if not _near(first[k], second[k], 2):
			differ = true
	_check(differ, "%s 7 変化速度のあるノイズは時刻で絵が変わる" % label)
	canvas.seek(1.7, false)
	await _read([])
	_check(_active_viewports() == 0, "%s 7 止めると描き直さない（描き直し待ち %d）" % [label, _active_viewports()])
	for i in 10:
		await process_frame
	_check(_active_viewports() == 0, "%s 7 10 コマ待っても描き直さない %d" % [label, _active_viewports()])
	_show([_window("obj.load('figure','四角形',0xffffff,100); obj.effect('ぼかし','範囲',20); obj.draw()")])
	canvas.seek(0.5, true)
	await _read([])
	canvas.seek(0.9, true)
	await _read([])
	var chain_ids := _chain_ids()
	canvas.seek(1.3, true)
	await _read([])
	_check(_active_viewports() == 0 and _chain_ids() == chain_ids and not chain_ids.is_empty(), "%s 7 ぼかしは再生中も作り直さず描き直さない %d" % [label, _active_viewports()])
	# 8：子画面の数。
	_show([_window("obj.load('figure','四角形',0xffffff,100); obj.effect('ぼかし','範囲',20); obj.draw()")])
	await _read([])
	var count := _viewport_count()
	var chains := Render.effect_chain_count()
	for i in 10:
		canvas.seek(0.5 + 0.01 * i)
		await _read([])
	_check(_viewport_count() == count and Render.effect_chain_count() == chains and chains >= 1,
		"%s 8 10 コマ進めても子画面 %d→%d・鎖 %d→%d が増えない" % [label, count, _viewport_count(), chains, Render.effect_chain_count()])
	_show([])
	await _read([])
	_check(_drawers().is_empty() and Render.effect_chain_count() == 0, "%s 8 物を消すと全部外れ、鎖が 0 %d" % [label, Render.effect_chain_count()])
	# 9：付け替え。
	var with_effect := "obj.setoption('drawtarget','tempbuffer',200,200); obj.load('figure','四角形',0xffffff,50); obj.draw(); obj.load('tempbuffer'); %s obj.setoption('drawtarget','framebuffer'); obj.draw()"
	var blue := "obj.effect('単色化','色',0x0000ff,'輝度を保持する',0);"
	_show([_window(with_effect % blue)])
	await _read([])
	var before := Render.effect_chain_count()
	_show([_window(with_effect % "")])
	got = await _read([Vector2(800, 400)])
	_check(before >= 1 and Render.effect_chain_count() == 0 and _near(got[0], white) and _slots_placed(), "%s 9 効果を外すと鎖が外れ、見た目が白 %d→%d %s" % [label, before, Render.effect_chain_count(), got[0].to_html(false)])
	_show([_window(with_effect % blue)])
	got = await _read([Vector2(800, 400)])
	_check(Render.effect_chain_count() >= 1 and _near(got[0], Color(0, 0, 1)) and _slots_placed(), "%s 9 逆に効果を足すと鎖ができて青 %s" % [label, got[0].to_html(false)])
	# 9b：回が減る書き換え（[効果, 後ろの回] → [効果']）。後ろの子画面を捨てても鎖の root が巻き込まれない。
	var long_source := "obj.load('figure','四角形',0xffffff,100); obj.effect('単色化','色',0xff0000,'輝度を保持する',0); obj.draw(); obj.setoption('drawtarget','tempbuffer',200,200); obj.load('figure','四角形',0xffffff,50); obj.draw(); obj.setoption('drawtarget','framebuffer'); obj.load('tempbuffer'); obj.draw()"
	var short_source := "obj.load('figure','四角形',0xffffff,100); obj.effect('単色化','色',0x0000ff,'輝度を保持する',0)"
	_show([_window(long_source)])
	await _read([])
	var long_slots := _slot_total()
	_show([_window(short_source)])
	got = await _read([Vector2(800, 400)])
	var short_slots := _slot_total()
	_check(short_slots < long_slots and _near(got[0], Color(0, 0, 1)) and _chains_alive() and _slots_placed(),
		"%s 9b 回が減っても効果の絵（青）が出て鎖は生きている 回 %d→%d %s" % [label, long_slots, short_slots, got[0].to_html(false)])
	var steady_viewports := _viewport_count()
	var steady_chains := Render.effect_chain_count()
	for k in 3:
		_show([_window(long_source)])
		await _read([])
		_show([_window(short_source)])
		got = await _read([Vector2(800, 400)])
	_check(_viewport_count() == steady_viewports and Render.effect_chain_count() == steady_chains and _near(got[0], Color(0, 0, 1)) and _chains_alive(),
		"%s 9b 行き来しても子画面 %d→%d・鎖 %d→%d が増えない" % [label, steady_viewports, _viewport_count(), steady_chains, Render.effect_chain_count()])
	# 11：合計の重さの上限。最初の効果までは絵が出て、超えた回から素通し。
	var heavy := Effects.item_of(["単色化", "色", 0x0000ff, "輝度を保持する", 0])
	var heavy_side := int(sqrt(16777216.0 / float(Effects.stage_count(heavy) + 1) * 0.8))
	var heavy_colors := ["0x0000ff", "0xff0000", "0x00ff00"]
	var heavy_source := "obj.clearbuffer('obj',%d,%d,0xffffff);" % [heavy_side, heavy_side]
	for color in heavy_colors:
		heavy_source += " obj.effect('単色化','色',%s,'輝度を保持する',0);" % color
	_show([_window(heavy_source)])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], Color(0, 0, 1)), "%s 11 上限の前までの効果（青）は描かれ、超えた回は素通し %s" % [label, got[0].to_html(false)])
	# 10：1回分の重さ。
	_show([_window("obj.clearbuffer('obj',2000,2000,0xffffff); obj.effect('発光','強さ',100); obj.ox = 0")])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], white), "%s 10 重すぎる1回は断られ、白い四角が描かれる %s" % [label, got[0].to_html(false)])
	# 13：前置きの効果だけの文は子画面を作らない。
	_show([_window("obj.effect('ぼかし','範囲',30)")])
	await _read([])
	_check(_drawers().is_empty() and Render.effect_chain_count() == 0, "%s 13 前置きだけの文は描き手の子画面を作らない" % label)
	# 14：canvas 全体の上限（3つまでは描き、4つ目は描かない）。
	var stages := Effects.stage_count(Effects.item_of(["ぼかし", "範囲", 1]))
	var side := int(sqrt(9000000.0 / float(stages + 1)))
	var colors := [0xff0000, 0x00ff00, 0x0000ff, 0xffff00]
	var tracks := []
	for k in 4:
		tracks.append(_track("h%d" % k, "obj.clearbuffer('obj',%d,%d,%d); obj.effect('ぼかし','範囲',1)" % [side, side, colors[k]]))
	_show(tracks)
	got = await _read([Vector2(800, 400)])
	_check(not _near(got[0], Color(1, 1, 0)), "%s 14 上限を超えた物は描かれない %s" % [label, got[0].to_html(false)])


func _drawers() -> Array:
	var found := []
	var stack: Array = [canvas]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Render.Drawer:
			found.append(node)
		stack.append_array(node.get_children())
	return found


func _all_viewports() -> Array:
	var found := []
	for drawer: Node in _drawers():
		var stack: Array = [drawer]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			if node is SubViewport:
				found.append(node)
			stack.append_array(node.get_children())
	return found


func _viewport_count() -> int:
	return _all_viewports().size()


func _active_viewports() -> int:
	var total := 0
	for viewport: SubViewport in _all_viewports():
		if RenderingServer.viewport_get_update_mode(viewport.get_viewport_rid()) != RenderingServer.VIEWPORT_UPDATE_DISABLED:
			total += 1
	return total


func _slot_total() -> int:
	var total := 0
	for drawer: Node in _drawers():
		total += drawer._slots.size()
	return total


# 全部の鎖の root が生きていて、木の中にある。
func _chains_alive() -> bool:
	for drawer: Node in _drawers():
		for key: Variant in drawer._chains:
			var chain_root: Node = drawer._chains[key].root
			if chain_root == null or not is_instance_valid(chain_root) or not chain_root.is_inside_tree() or chain_root.is_queued_for_deletion():
				return false
	return true


func _chain_ids() -> Array:
	var ids := []
	for drawer: Node in _drawers():
		for key: Variant in drawer._chains:
			ids.append(drawer._chains[key].root.get_instance_id())
	return ids


# 全部の回の子画面が、Drawer の下にある（最後の回は Drawer の直下）。
func _slots_placed() -> bool:
	for drawer: Node in _drawers():
		if drawer._slots.is_empty():
			continue
		for slot: Node in drawer._slots:
			if not drawer.is_ancestor_of(slot):
				return false
		if drawer._chains.has(drawer._slots.size() - 1):
			continue
		if drawer._slots[drawer._slots.size() - 1].get_parent() != drawer:
			return false
	return true


func _show(tracks: Array) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _read(points: Array) -> Array:
	for i in 3:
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
