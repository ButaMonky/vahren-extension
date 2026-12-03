# 入れ子の演出を実際の描画面に映し、三階層を入れ替えたときの画像と描画先を照合する。
# 異なる解像度、同時に使う枚数、空白区間と終了時の解放も確認する。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const CLEAR := Color("#10171f")
const SMALL := Vector2i(640, 360)
const FULL := Vector2i(1920, 1080)

var _ok := 0
var _ng := 0


# シーンツリーと描画サーバーの準備後に試験を開始する。
func _initialize() -> void:
	call_deferred("_run")


# 画素を取得できる実画面で、発色と透過を区別できる専用の下見を開く。
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "実画面のGodotで起動する")
	else:
		var image := Image.create_empty(32, 16, false, Image.FORMAT_RGBA8)
		image.fill(Color.TRANSPARENT)
		image.fill_rect(Rect2i(0, 0, 16, 16), Color.GREEN)
		var path := ProjectSettings.globalize_path("user://surface-reuse-%s.png" % Time.get_ticks_usec())
		if _check(image.save_png(path) == OK, "左だけに緑を描いた透過素材を用意する"):
			var view := SubViewport.new()
			view.disable_3d = true
			view.size = SMALL
			view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			root.add_child(view)
			var canvas := Canvas.new()
			canvas.size = SMALL
			view.add_child(canvas)
			await _switch_and_rewind(view, canvas, path)
			await _resize_and_release(view, canvas)
			view.queue_free()
			await process_frame
			DirAccess.remove_absolute(path)
	print("入れ子の描画先再利用　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 一枚を残したまま、その手前または奥の三階層を別の三階層へ入れ替える。
func _switch_and_rewind(view: SubViewport, canvas: Control, path: String) -> void:
	var red := _nested("red", _solid("#ff0000ff"))
	var green := _nested("green", {"duration":4.0, "tracks":[
		{"id":"image", "kind":"background", "start":0.0, "end":4.0, "source":path}]})
	var blue := _link("fixed", 0, 2, _solid("#0000ffff"))
	blue.mask = {"kind":"rectangle", "x":0.0, "y":0.0, "width":1300.0, "height":1080.0}
	var outgoing := _link("A", 0, 1, red)
	outgoing.mask = {"kind":"rectangle", "x":600.0, "y":0.0, "width":1320.0, "height":1080.0}
	var incoming := _link("B", 1, 2, green)
	incoming.properties = {"opacity":0.5}
	var last := _link("one", 2, 2.25, _solid("#ff0000ff"))
	canvas.present({"duration":3.0, "tracks":[outgoing, blue, incoming, last]})
	canvas.seek(0.25)
	await _drawn()
	var first := _path_surfaces(canvas, ["A", "red_outer", "red_inner"])
	var fixed := _path_surfaces(canvas, ["fixed"])
	if not _check(first.size() == 3 and fixed.size() == 1, "三階層と常時見える青い帯がそれぞれ描画先を持つ"):
		return
	var first_pixels := _samples(view)
	_check(_matches(first_pixels, [Color.BLUE, Color.BLUE, Color.RED]), "最初は青い帯が赤に重なり、青いマスクの外は赤")
	canvas.seek(1.25)
	await _drawn()
	var second := _path_surfaces(canvas, ["B", "green_outer", "green_inner"])
	_check(second == first, "新しい三階層の各描画先は同じ実体とGPUのRIDを使う")
	_check(_path_surfaces(canvas, ["fixed"]) == fixed, "切り替わらない帯の描画先を保つ")
	_check(_surface_count(canvas) == 4, "切り替え後に残る描画先は実際に使う四枚")
	var second_pixels := _samples(view)
	_check(_matches(second_pixels, [Color(0, 0.5, 0.5), Color.BLUE, CLEAR]),
		"前の帯のマスクは外れ、緑が青の手前に半透明で重なり、透過部には青または背景が見える")
	if second.size() == 3:
		var leaf := instance_from_id(second[2][0]) as SubViewport
		var rendered := leaf.get_texture().get_image()
		_check(_near(_point(rendered, 0.2), Color.GREEN) and _point(rendered, 0.85).a < 0.02,
			"末端の透明部分にも以前の赤が残らない")
	canvas.seek(0.25)
	await _drawn()
	_check(_path_surfaces(canvas, ["A", "red_outer", "red_inner"]) == first and _samples(view) == first_pixels,
		"逆方向に戻ると三階層の描画先と先ほどの画素が一致")
	canvas.seek(1.25)
	await _drawn()
	_check(_samples(view) == second_pixels, "同じ時刻に再び進めても透過と重なりが一致")
	var retained := _path_surfaces(canvas, ["B", "green_outer", "green_inner"])
	var idle_before := _surfaces_idle(canvas)
	canvas.seek(1.25)
	_check(idle_before and _surfaces_idle(canvas), "描画済みの同じ時刻を指定しても子孫の描画面を再更新しない")
	# エディターが参照の変更を下見する際と同じく、帯のIDを維持して解決後の台本を渡す。
	var replacement := incoming.duplicate()
	replacement.shot = _nested("green", _solid("#ff0000ff"))
	canvas.shot = {"duration":3.0, "tracks":[outgoing, blue, replacement, last]}
	canvas.seek(1.25)
	await process_frame
	await RenderingServer.frame_post_draw
	var magenta := Color(0.5, 0.0, 0.5)
	_check(_path_surfaces(canvas, ["B", "green_outer", "green_inner"]) == retained and
		_matches(_samples(view), [magenta, magenta, CLEAR.lerp(Color.RED, 0.5)]),
		"帯のIDが同じ参照を差し替えても、最初の描画で三階層の新しい赤が見える")
	canvas.seek(2.1)
	await _drawn()
	var remaining := _path_surfaces(canvas, ["one"])
	_check(remaining.size() == 1 and _surface_count(canvas) == 1 and _matches(_samples(view), [Color.RED, Color.RED, Color.RED]),
		"四枚から一枚へ切り替えた時点で余りを解放し、新しい単色だけを映す")
	canvas.seek(2.5)
	await _drawn()
	_check(_surface_count(canvas) == 0 and _released(first + second + fixed + remaining), "空白区間ではすべての実体を解放する")
	_check(_matches(_samples(view), [CLEAR, CLEAR, CLEAR]), "空白区間に直前の画素を表示しない")


# 1080p四枚分の既存予算を越えると解像度が変わるので、以前の描画先が渡らないことを検査する。
func _resize_and_release(view: SubViewport, canvas: Control) -> void:
	view.size = FULL
	canvas.size = FULL
	var tracks := [_link("before", 0, 1, _solid("#ff0000ff"))]
	for i in 5:
		tracks.append(_link("after_%d" % i, 1, 2, _solid("#0000ffff")))
	canvas.present({"duration":3.0, "tracks":tracks})
	canvas.seek(0.25)
	await _drawn()
	var initial := _path_surfaces(canvas, ["before"])
	var original: SubViewport = canvas._compositions.before
	_check(original.size == FULL, "一枚のときは1080pを使用")
	canvas.seek(1.25)
	await _drawn()
	var active: Array = []
	var area := 0
	for id: String in canvas._compositions:
		var surface: SubViewport = canvas._compositions[id]
		active.append_array(_path_surfaces(canvas, [id]))
		area += surface.size.x * surface.size.y
	_check(active.size() == 5 and _surface_count(canvas) == 5 and area <= FULL.x * FULL.y * 4,
		"五枚同時の描画でも合計は1080p四枚分以下に収まる")
	_check(_released(initial) and not active.has(initial[0]), "解像度の違う以前の一枚を再利用しない")
	canvas.present({"duration":1.0, "tracks":[]})
	await _drawn()
	_check(_surface_count(canvas) == 0 and _released(active), "別の空の演出を開くと五枚とも解放")
	canvas.present({"duration":1.0, "tracks":[_link("last", 0, 1, _solid("#ff0000ff"))]})
	var last := _path_surfaces(canvas, ["last"])
	canvas.queue_free()
	await process_frame
	await process_frame
	_check(last.size() == 1 and _released(last), "描画中の演出を閉じても子の描画先を解放する")


# 子の中に二段入れて、親から末端まで合計三つのSubViewportを作る。
func _nested(prefix: String, leaf: Dictionary) -> Dictionary:
	var middle := {"duration":4.0, "tracks":[_link(prefix + "_inner", 0, 4, leaf)]}
	return {"duration":4.0, "tracks":[_link(prefix + "_outer", 0, 4, middle)]}


# 既存の「演出」トラックと「効果」の形で再生用の場面を作る。
func _link(id: String, start: float, end: float, child: Dictionary) -> Dictionary:
	return {"id":id, "kind":"composition", "start":start, "end":end, "shot":child}


# 演出座標の全面を不透明な単色で描く。
func _solid(color: String) -> Dictionary:
	return {"duration":4.0, "tracks":[{"id":"color", "kind":"effect", "start":0.0, "end":4.0,
		"properties":{"color":color, "opacity":1.0}}]}


# 参照を保持せず、各階層のノード、ビューポート、テクスチャの識別子を控える。
func _path_surfaces(canvas: Control, path: Array) -> Array:
	var found := []
	for id: String in path:
		if not canvas._compositions.has(id):
			break
		var surface: SubViewport = canvas._compositions[id]
		found.append([surface.get_instance_id(), surface.get_viewport_rid(), surface.get_texture().get_rid()])
		canvas = surface.get_child(0)
	return found


# 再利用されなかったノードがキューから解放されたことを確認する。
func _released(entries: Array) -> bool:
	for entry: Array in entries:
		if is_instance_id_valid(entry[0]):
			return false
	return true


# 非表示にしただけの予備面も子孫から数えられるようにする。
func _surface_count(canvas: Control) -> int:
	return canvas.find_children("*", "SubViewport", true, false).size()


# ノードに残る最後の設定値ではなく、描画サーバー上で更新要求が消費された状態を調べる。
func _surfaces_idle(canvas: Control) -> bool:
	for surface: SubViewport in canvas.find_children("*", "SubViewport", true, false):
		if RenderingServer.viewport_get_update_mode(surface.get_viewport_rid()) != RenderingServer.VIEWPORT_UPDATE_DISABLED:
			return false
	return true


# 三段の子画面が更新された後の描画完了を待つ。
func _drawn() -> void:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw


# 青と重なる左、緑だけが透明な中央、両方が透明な右の画素を読む。
func _samples(view: SubViewport) -> Array:
	var rendered := view.get_texture().get_image()
	return [_point(rendered, 0.2), _point(rendered, 0.6), _point(rendered, 0.85)]


# マスクと透過画像の境界から離れた画素を選ぶ。
func _point(rendered: Image, fraction: float) -> Color:
	return rendered.get_pixel(int(rendered.get_width() * fraction), rendered.get_height() >> 1)


# GPUの色丸めを許し、各サンプルの順序と色を照合する。
func _matches(actual: Array, expected: Array) -> bool:
	for i in expected.size():
		if not _near(actual[i], expected[i]):
			print("画素 %d　実測 %s　期待 %s" % [i, actual[i], expected[i]])
			return false
	return true


# 透過を含むRGBAの誤差を比べる。
func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.035 and absf(a.g - b.g) < 0.035 and absf(a.b - b.b) < 0.035 and absf(a.a - b.a) < 0.035


# 不一致だけ詳細を出し、終了コードに反映する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + label)
	return ok
