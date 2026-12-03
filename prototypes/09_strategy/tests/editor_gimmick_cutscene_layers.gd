# 二つの演出を同じ戦場に入れ、開始・終了・巻き戻しと重ね順を確かめる。
# 真上・斜めの下見と、書き出した地図で行う通常戦闘の画面も調べる。
extends "res://tests/editor_gimmick_bridge_preview.gd"

const GLOW := "発光"
const CAPTION := "合図"
const TOGETHER := 1.5
const BEFORE := 0.25
const OVERLAP := Vector2(960, 472)
const LEFT := Vector2(660, 472)
const RIGHT := Vector2(1230, 472)
const CLEAR_LEFT := Vector2(360, 472)
const CLEAR_RIGHT := Vector2(1560, 472)
const STAGE := Vector2(1920, 1080)


# 台本を開き、編集画面から設定してから通常戦闘へ渡す。
func _initialize() -> void:
	await launch()
	ed.new_tab(32, 24)
	ed.set_mode("gimmick")
	var sky := temp_dir.path_join("光.png")
	var sign := temp_dir.path_join("札.png")
	var images := _write_color(sky, Color("#23dfec")) and _write_color(sign, Color("#e626b0"))
	check("試験用の小さな参照画像を作る", images)
	if not images:
		await finish("戦闘演出の重なり")
		return
	ed.new_gimmick_doc("", _layer_fixture(sky, sign))
	ed.split_view.restore({"enabled": true, "active": "iso", "linked": false, "ratio": 0.46,
		"centers": {"top": Vector2(16, 12), "iso": Vector2(16, 12)},
		"zooms": {"top": 1.1, "iso": 1.1}})
	ed.minimap.hide()
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.select_event(ed.gimmick_docs.size() - 1)
	tool._timeline.px_per_sec = 120.0
	tool._timeline.scroll = 0.0
	_apply_order(tool, 0, -1000)
	_apply_order(tool, 1, 1000)
	var view_ok := await _check_editor(tool)
	if view_ok:
		await _check_orders(tool)
		_apply_order(tool, 0, -1000)
		_apply_order(tool, 1, 1000)
		tool.stop()
		var path := temp_dir.path_join("演出を重ねた戦場.json")
		var exported: bool = ed._export_map(path)
		check("重ね順を設定した地図を通常戦闘用に書き出す", exported)
		if exported:
			await _check_battle(path)
	await finish("戦闘演出の重なり")


# 参照画像を地図と同じ一時フォルダーに作る。
func _write_color(path: String, color: Color) -> bool:
	var image := Image.create_empty(16, 9, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image.save_png(path) == OK


# 開始と終了をずらし、絵の一部分だけが重なるようにする。
func _layer_fixture(sky: String, sign: String) -> Dictionary:
	return {"format": "vahren-gimmick", "version": 1, "name": "発光と合図の台本",
		"start": {"type": "time", "t": 0}, "tracks": [
			{"type": "cutscene", "at": 0.5, "shot_name": GLOW, "shot": {"duration": 2.0, "tracks": [
				{"id": "glow_art", "kind": "background", "source": sky, "start": 0.0, "end": 2.0,
					"properties": {"x": 560.0, "y": 280.0, "scale": 0.30}},
				{"id": "glow", "kind": "region_glow", "start": 0.0, "end": 2.0,
					"region": {"x": 520.0, "y": 250.0, "width": 660.0, "height": 390.0},
					"properties": {"strength": 125.0, "threshold": 40.0}},
				{"id": "smoke", "kind": "particle", "start": 0.0, "end": 2.0,
					"properties": {"x": 725.0, "y": 760.0, "size": 96.0, "color": "#c6c9c5d9"},
					"emitter": {"rate": 22, "lifetime": 1.45, "angle": 0.0, "spread": 42.0,
						"speed": 110.0, "gravity": 0.0, "seed": 731}},
			]}},
			{"type": "cutscene", "at": 1.0, "shot_name": CAPTION, "shot": {"duration": 2.0, "tracks": [
				{"id": "sign_art", "kind": "background", "source": sign, "start": 0.0, "end": 2.0,
					"properties": {"x": 850.0, "y": 400.0, "scale": 0.25}},
				{"id": "sign_caption", "kind": "caption", "start": 0.0, "end": 2.0,
					"properties": {"x": 1000.0, "y": 550.0, "text": CAPTION}},
			]}},
		]}


# 設定画面で値を変更し、台本に任意の整数として保存されることを確かめる。
func _apply_order(tool, index: int, value: Variant) -> void:
	tool.select(index)
	var toggle := ed.find_child("BattleCutsceneOverlap", true, false) as CheckBox
	var order := ed.find_child("BattleCutsceneOrder", true, false) as SpinBox
	check("演出の設定欄で重ねるかと描く順を選べる", toggle != null and order != null)
	if toggle == null or order == null:
		return
	var track: Dictionary = tool.tracks()[index]
	check("重ね順の設定欄は保存済みの値を表示し、範囲内の整数を受け付ける",
		toggle.button_pressed == track.has("cutscene_order") and order.editable == toggle.button_pressed
		and int(order.value) == int(track.get("cutscene_order", 0))
		and order.min_value == -1000.0 and order.max_value == 1000.0 and order.step == 1.0)
	toggle.button_pressed = value != null
	if value != null:
		order.value = float(value)
	check("重ねる設定だけ整数の重ね順を台本に残す",
		not track.has("cutscene_order") if value == null else
		typeof(track.get("cutscene_order")) == TYPE_INT and track.cutscene_order == value)


# 画面で前後に時間を動かし、指定時刻ごとに見える場面を読む。
func _check_editor(tool) -> bool:
	tool.seek(BEFORE)
	var space: Rect2 = ed.split_view.space.get_global_rect()
	var top: Rect2 = ed.split_view.area("top")
	var iso: Rect2 = ed.split_view.area("iso")
	var field_before := await _screen()
	check("最初の演出が始まる前は地図だけ", _visible_layers(tool._gv).is_empty())
	tool.seek(0.5)
	check("発光の開始時刻から発光だけを表示する", _layer_names(tool._gv) == [GLOW])
	tool.seek(1.0)
	check("合図の開始時刻から二つの場面を表示する", _layer_names(tool._gv) == [GLOW, CAPTION])
	await scrub(tool, TOGETHER)
	var layers := _visible_layers(tool._gv)
	var both := _layer_names(tool._gv) == [GLOW, CAPTION]
	check("同じコマで発光を下、合図を上に描く", both)
	if not both:
		return false
	var glow = layers[0]
	var caption = layers[1]
	check("二つの場面は独立した時刻で発光・煙・字幕を描く",
		is_equal_approx(glow.seconds, 1.0) and is_equal_approx(caption.seconds, 0.5)
		and glow._pose.glow_regions.size() == 1 and glow._pose.particles.size() == 1
		and caption._pose.captions.size() == 1
		and caption._pose.captions[0].pose.text == CAPTION)
	check("真上と斜めを並べた地図の範囲に演出を収める",
		glow.get_global_rect().is_equal_approx(space) and caption.get_global_rect().is_equal_approx(space))
	var overlap := await _screen()
	check("真上では発光、斜めでは合図の札が見え、重なるところでは札が上になる",
		top.has_point(Vector2(_stage_point(space, LEFT))) and iso.has_point(Vector2(_stage_point(space, RIGHT)))
		and _shows_both(overlap, space))
	var clear_left := _stage_point(space, CLEAR_LEFT)
	var clear_right := _stage_point(space, CLEAR_RIGHT)
	check("演出の透明なところから真上と斜めの地図が見える",
		top.has_point(Vector2(clear_left)) and iso.has_point(Vector2(clear_right))
		and _pixel(field_before, clear_left).is_equal_approx(_pixel(overlap, clear_left))
		and _pixel(field_before, clear_right).is_equal_approx(_pixel(overlap, clear_right)))
	tool.seek(2.5)
	check("発光の終了時刻で合図だけが残る", _layer_names(tool._gv) == [CAPTION])
	tool.seek(3.0)
	check("合図の終了時刻で地図だけに戻る", _visible_layers(tool._gv).is_empty())
	await scrub(tool, TOGETHER)
	check("タイムラインを逆に動かすと同じ重なりが戻る",
		_layer_names(tool._gv) == [GLOW, CAPTION] and _shows_both(await _screen(), space))
	await scrub(tool, BEFORE)
	check("最初の演出より前に巻き戻すと地図だけに戻る", _visible_layers(tool._gv).is_empty())
	return true


# 順を入れ替えた設定、同値、従来の設定、混在を同じ二つの場面で調べる。
func _check_orders(tool) -> void:
	_apply_order(tool, 1, -1000)
	_apply_order(tool, 0, 1000)
	tool.seek(TOGETHER)
	var space: Rect2 = ed.split_view.space.get_global_rect()
	var reverse := await _screen()
	check("数字を入れ替えると発光が札の上に来る", _layer_names(tool._gv) == [CAPTION, GLOW]
		and _cyan(_pixel(reverse, _stage_point(space, OVERLAP))))
	_apply_order(tool, 0, -1000)
	tool.seek(TOGETHER)
	check("同じ数字なら台本で後ろにある合図が上になる",
		_layer_names(tool._gv) == [GLOW, CAPTION] and _shows_both(await _screen(), space))
	_apply_order(tool, 1, null)
	tool.seek(TOGETHER)
	check("従来の合図は重ねる設定の発光より下に来る", _layer_names(tool._gv) == [CAPTION, GLOW])
	_apply_order(tool, 0, null)
	tool.seek(TOGETHER)
	check("二つとも設定を外すと後から始まった合図だけを出す", _layer_names(tool._gv) == [CAPTION])


# 書き出した地図を通常戦闘で開き、実際の進行から表示を更新する。
func _check_battle(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 3, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 30, "y": 21, "facing": [-1, 0], "troops": []}]}}
	var battle: Node = load("res://scenes/main.tscn").instantiate()
	ed.hide()
	ed._ui.hide()
	ed.camera.enabled = false
	root.add_child(battle)
	battle.camera.make_current()
	battle.set_process(false)
	battle.paused = true
	await settle()
	_tick_battle(battle, BEFORE)
	check("通常戦闘でも演出の開始前は戦場が見える", _visible_layers(battle.gimmick_view).is_empty())
	_tick_battle(battle, TOGETHER)
	var layers := _visible_layers(battle.gimmick_view)
	var image := await _screen()
	var stage: Rect2 = root.get_visible_rect()
	check("通常戦闘の画面でも発光と合図を同じ順に重ねる",
		_layer_names(battle.gimmick_view) == [GLOW, CAPTION] and _shows_both(image, stage))
	if layers.size() == 2:
		check("通常戦闘の演出は画面全体に置く", layers[0].get_global_rect().is_equal_approx(stage)
			and layers[1].get_global_rect().is_equal_approx(stage))
	var screenshot := OS.get_environment("VAHREN_CUTSCENE_LAYERS_CAPTURE")
	if not screenshot.is_empty():
		check("通常戦闘で二つの演出が重なる画像を保存する", image.save_png(screenshot) == OK)
	_tick_battle(battle, 2.6)
	check("通常戦闘でも先に終わる発光だけ消える", _layer_names(battle.gimmick_view) == [CAPTION])
	_tick_battle(battle, 3.1)
	check("通常戦闘でも両方終わると戦場に戻る", _visible_layers(battle.gimmick_view).is_empty())
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


# 通常戦闘の計算と描画を指定時刻まで進める。
func _tick_battle(battle: Node, seconds: float) -> void:
	var sim = battle.sim
	for index in range(sim.tick, roundi(seconds / sim.dt)):
		sim.step()
		battle.view.on_step()
	battle._process(0.0)


# 表示先の子が並ぶ順に、そのコマで見えている演出を読む。
func _visible_layers(view: Node) -> Array[Control]:
	var result: Array[Control] = []
	if view == null:
		return result
	var layer := view.get("_cutscene_layer") as CanvasLayer
	if layer == null:
		return result
	for child in layer.get_children():
		var canvas := child as Control
		if canvas != null and canvas.is_visible_in_tree():
			result.append(canvas)
	return result


# 場面を構成するトラックから、実際に表示中の演出を区別する。
func _layer_names(view: Node) -> Array[String]:
	var result: Array[String] = []
	for canvas in _visible_layers(view):
		var shot: Dictionary = canvas.get("shot")
		if not shot.get("tracks", []).is_empty():
			result.append(GLOW if shot.tracks[0].id == "glow_art" else CAPTION)
	return result


# 発光の小画面も更新されてから画像を読む。
func _screen() -> Image:
	await settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# 1920×1080 の演出の座標から、実際の表示先の画面座標を出す。
func _stage_point(space: Rect2, point: Vector2) -> Vector2i:
	var scale := minf(space.size.x / STAGE.x, space.size.y / STAGE.y)
	return Vector2i(space.get_center() + (point - STAGE * 0.5) * scale)


# 画面の端の外を読まずに、色を照合する場所の画素を返す。
func _pixel(image: Image, point: Vector2i) -> Color:
	return image.get_pixelv(point) if Rect2i(Vector2i.ZERO, image.get_size()).has_point(point) else Color.BLACK


# 水色の発光を地図や合図の札から区別する。
func _cyan(color: Color) -> bool:
	return color.g > color.r + 0.20 and color.b > color.r + 0.20


# 左に発光、右と重なりの中央に合図の札が見えることを画素で確かめる。
func _shows_both(image: Image, space: Rect2) -> bool:
	if not _cyan(_pixel(image, _stage_point(space, LEFT))):
		return false
	for probe in [OVERLAP, RIGHT]:
		var color := _pixel(image, _stage_point(space, probe))
		if color.r <= color.g + 0.25 or color.b <= color.g + 0.25:
			return false
	return true
