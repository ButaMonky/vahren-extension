# #973：演出の3Dの段の部品。カメラ（TASK-119 の値）と光源（点・スポット・平行・面・線、色・数・位置自由）。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_3d_lights.gd
extends SceneTree

const Scene3D := preload("res://scripts/strategy/cutscene_3d.gd")
const OUT := "user://cutscene_3d"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	print("描き方：", RenderingServer.get_current_rendering_method())
	var white := _white(200, 200)
	var dark := {"color": "#000000", "energy": 0.0}

	# 1) 光が無く環境光だけ：Z=0 の板は 2D と同じ位置・大きさ（960,540 を中心に 200px）。
	var flat := await _render("ambient", {"ambient": {"color": "#ffffff", "energy": 1.0},
		"boards": [{"texture": white, "lit": false}]})
	_check(flat.get_pixel(960, 540).r > 0.9 and flat.get_pixel(862, 540).a > 0.9 and flat.get_pixel(1058, 540).a > 0.9, "Z=0 の板は 2D と同じ位置に出る（中心 960,540）")
	_check(flat.get_pixel(855, 540).a < 0.1 and flat.get_pixel(1065, 540).a < 0.1, "大きさも 2D と同じ（200px の外は透明）")
	var far := await _render("far", {"ambient": {"color": "#ffffff", "energy": 1.0},
		"boards": [{"texture": white, "lit": false, "z": 1024}]})
	_check(far.get_pixel(960 + 45, 540).a > 0.9 and far.get_pixel(960 + 60, 540).a < 0.1, "Z=1024 の板は半分の大きさに見える（遠近）")

	# 2) 色つきの点光源を左右に：左が赤く、右が青い。
	var colored := await _render("two_points", {"ambient": dark, "boards": [{"texture": _white(800, 400)}], "lights": [
		{"type": "point", "color": "#ff2020", "energy": 3.0, "range": 600, "x": 700, "y": 540, "z": -150},
		{"type": "point", "color": "#2040ff", "energy": 3.0, "range": 600, "x": 1220, "y": 540, "z": -150}]})
	var left := colored.get_pixel(700, 540)
	var right := colored.get_pixel(1220, 540)
	_check(left.r > left.b + 0.2 and right.b > right.r + 0.2, "色つきの点光源：左は赤、右は青（%s / %s）" % [left, right])

	# 3) 光源が無ければ暗い（環境光 0）。
	var unlit := await _render("dark", {"ambient": dark, "boards": [{"texture": _white(800, 400)}]})
	_check(unlit.get_pixel(960, 540).r < 0.05, "光源も環境光も無ければ暗い")

	# 4) 面光源（長方形）と線光源（細長い面）。
	var area := await _render("area", {"ambient": dark, "boards": [{"texture": _white(800, 400)}], "lights": [
		{"type": "area", "color": "#ffe0a0", "energy": 4.0, "range": 800, "width": 300, "height": 150, "x": 960, "y": 540, "z": -120}]})
	_check(area.get_pixel(960, 540).r > 0.2, "面光源で板が照らされる（%.2f）" % area.get_pixel(960, 540).r)
	var line := await _render("line", {"ambient": dark, "boards": [{"texture": _white(800, 400)}], "lights": [
		{"type": "line", "color": "#80ffd0", "energy": 6.0, "range": 600, "length": 700, "thickness": 4, "x": 960, "y": 460, "z": -60}]})
	var near_line := line.get_pixel(960, 470)
	var off_line := line.get_pixel(960, 700)
	_check(near_line.g > 0.15 and near_line.g > off_line.g + 0.05, "線光源：線の近くが明るく、離れると暗い（%.2f / %.2f）" % [near_line.g, off_line.g])
	_check(near_line.g > near_line.r, "線光源の色（青緑）が付く")

	# 5) スポットと平行光。
	var spot := await _render("spot", {"ambient": dark, "boards": [{"texture": _white(800, 400)}], "lights": [
		{"type": "spot", "color": "#ffffff", "energy": 8.0, "range": 1500, "angle": 10, "x": 960, "y": 540, "z": -600, "target_x": 960, "target_y": 540, "target_z": 0}]})
	_check(spot.get_pixel(960, 540).r > 0.3 and spot.get_pixel(1300, 540).r < 0.05, "スポット：真ん中だけ照らす")
	var sun := await _render("directional", {"ambient": dark, "boards": [{"texture": _white(800, 400)}], "lights": [
		{"type": "directional", "color": "#ffffff", "energy": 1.0, "x": 960, "y": 540, "z": -100, "target_x": 960, "target_y": 540, "target_z": 0}]})
	_check(sun.get_pixel(700, 450).r > 0.5 and absf(sun.get_pixel(700, 450).r - sun.get_pixel(1200, 600).r) < 0.05, "平行光：板全体が同じ明るさ")

	# 6) 光源の数は自由：12 個並べる。
	var many_lights := []
	for i in 12:
		many_lights.append({"type": "point", "color": Color.from_hsv(i / 12.0, 0.8, 1.0).to_html(), "energy": 2.0, "range": 200,
			"x": 600 + i * 65, "y": 540, "z": -60})
	var many := await _render("many", {"ambient": dark, "boards": [{"texture": _white(900, 300)}], "lights": many_lights})
	var lit_spots := 0
	for i in 12:
		if many.get_pixel(600 + i * 65, 540).get_luminance() > 0.1:
			lit_spots += 1
	_check(lit_spots == 12, "光源を 12 個置ける（照らされた所 %d）" % lit_spots)

	# 7) キー：光源の位置が時間で動く。カメラもキーで動く。
	var chain := Scene3D.new()
	root.add_child(chain)
	chain.setup({"ambient": dark, "boards": [{"texture": _white(800, 400)}], "lights": [
		{"type": "point", "color": "#ffffff", "energy": 3.0, "range": 300, "x": 700, "y": 540, "z": -80,
		 "keys": {"x": [[0.0, 700, "linear"], [1.0, 1220, "linear"]]}}]})
	await _frames()
	var t0 := chain.output.get_image()
	chain.update(1.0)
	await _frames()
	var t1 := chain.output.get_image()
	_check(t0.get_pixel(700, 540).r > t0.get_pixel(1220, 540).r and t1.get_pixel(1220, 540).r > t1.get_pixel(700, 540).r, "キーで光源が左から右へ動く")
	chain.queue_free()

	# 8) 影：スポットの前に小さな板を置くと、後ろの板に影が落ちる（Forward+ と Compatibility の両方で点・スポットの影は出る）。
	var shadow := await _render("shadow", {"ambient": dark, "boards": [
		{"texture": _white(800, 400)}, {"texture": _white(80, 80), "z": -200}], "lights": [
		{"type": "spot", "color": "#ffffff", "energy": 2.0, "range": 2000, "angle": 35, "shadow": true, "x": 700, "y": 540, "z": -700}]})
	# 光は左手前から。影は後ろの板の x≒1064 を中心に落ちる（手前の板そのものは 960±48 に見える）。
	var behind := shadow.get_pixel(1250, 540)
	_check(behind.r > 0.2, "影のまわりは照らされている（%.2f）" % behind.r)
	var in_shadow := shadow.get_pixel(1075, 540)
	_check(in_shadow.r < behind.r - 0.15, "手前の板の影が後ろの板に落ちる（%.2f と %.2f）" % [in_shadow.r, behind.r])

	# 面光源の影（Forward+ だけ。Compatibility では影なしで光る）。
	var area_shadow := await _render("area_shadow", {"ambient": dark, "boards": [
		{"texture": _white(800, 400)}, {"texture": _white(80, 80), "z": -200}], "lights": [
		{"type": "area", "color": "#ffffff", "energy": 3.0, "range": 2000, "width": 120, "height": 120, "shadow": true,
		 "x": 700, "y": 540, "z": -700, "target_x": 960, "target_y": 540, "target_z": 0}]})
	var area_lit := area_shadow.get_pixel(1250, 540)
	var area_dark := area_shadow.get_pixel(1075, 540)
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		_check(area_dark.r < area_lit.r - 0.1, "面光源の影が落ちる（Forward+）（%.2f と %.2f）" % [area_dark.r, area_lit.r])
	else:
		_check(area_lit.r > 0.05, "Compatibility では面光源は影なしで光る")
	_check(Scene3D.validate({"lights": [{"type": "laser"}]}) != "", "検査：知らない光源の種類は弾く")
	_check(Scene3D.validate({"camera": {"x": 1, "y": 1, "z": 1, "target_x": 1, "target_y": 1, "target_z": 1}}) != "", "検査：カメラの位置と目標が同じは弾く")
	_check(Scene3D.validate({"lights": [{"type": "line", "energy": 2}]}) == "", "検査：線光源は通る")
	print("3Dの段と光源　成功 %d、失敗 %d（絵：%s）" % [_passed, _failed, ProjectSettings.globalize_path(OUT)])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _render(label: String, scene: Dictionary) -> Image:
	var chain := Scene3D.new()
	root.add_child(chain)
	chain.setup(scene)
	await _frames()
	var image := chain.output.get_image()
	image.save_png(OUT.path_join(label + ".png"))
	chain.queue_free()
	return image


func _frames() -> void:
	for i in 5:
		await process_frame


func _white(w: int, h: int) -> ImageTexture:
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	return ImageTexture.create_from_image(image)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
