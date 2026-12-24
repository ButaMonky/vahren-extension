# パーティクル拡張②④（docs/codex/tasks/PARTICLE-OBJECT-SOURCE.md）の画面つきの試験。
# 立ち絵の帯から粒を出してワイプで人物を粒にほどく・歩く人物に粒が付いていく様子を共通キャンバスで描き、
# 右パネルで「舞台の物（帯）」と付いていく先を選んで保存できることを確かめる。
# 画面ありで動かす：xvfb-run -a godot --rendering-driver opengl3 --path . --script res://tests/editor_gpu_particle_object_source_view.gd
# 環境変数 VAHREN_GPU_OBJECT_PNG にフォルダーを渡すと、見た目の確認用の PNG を書き出す。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Presets := preload("res://scripts/strategy/cutscene_gpu_presets.gd")
const FrameRender := preload("res://scripts/strategy/cutscene_frame_render.gd")
const FIGURE := "res://assets/chips/knight_0.png"
# Live2D のように動くボーンの人物。
const BONE := "res://library/共通/motions/temae_yarare_sample/motion.json"


# 書き出しの部品（FrameRender）に渡す、編集画面の下見の代わり。
class StubCanvas extends Control:
	var shot := {}
	var _preview_hidden := {}
	var _preview_muted := {}
	var _preview_solo := ""

class BoardStub extends Control:
	var _canvas: StubCanvas

var passed := 0
var failed := 0
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("NG: 描画付きで実行してください。")
		quit(1)
		return
	_out = OS.get_environment("VAHREN_GPU_OBJECT_PNG")
	if not _out.is_empty():
		DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(1920, 1080)
	await _check_canvas(Canvas, "共通キャンバス")
	await _check_canvas(PreviewCanvas, "下見のキャンバス")
	await _check_glow_scene()
	await _check_bone(Canvas, "ボーン_共通キャンバス")
	await _check_bone(PreviewCanvas, "ボーン_下見のキャンバス")
	await _check_bone_glow()
	await _check_bone_export()
	await _check_first_frame()
	await _check_unusable()
	await _check_panel()
	print("GPU粒子の舞台の物（画面）　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 歩く人物（x が 700→1200）と、その人物から粒を出して消える帯・頭の上に付いていく光の帯。
func _scene(with_bands := true) -> Dictionary:
	var tracks: Array = [
		{"kind": "effect", "id": "night", "start": 0.0, "end": 4.0, "properties": {"color": "#18203aff"}},
		{"kind": "portrait", "id": "hero", "start": 0.0, "end": 4.0, "source": FIGURE,
			"properties": {"x": 700.0, "y": 560.0, "scale": 8.0},
			"keys": {"x": [[0.0, 700.0, "linear"], [4.0, 1200.0, "linear"]]}}]
	if with_bands:
		var vanish := Presets.make("object_vanish")
		vanish.emitter.target = "hero"
		tracks.append({"kind": Cuts.GPU_PARTICLE, "id": "vanish", "start": 1.0, "end": 4.0, "gpu": vanish})
		tracks.append({"kind": Cuts.GPU_PARTICLE, "id": "aura", "start": 0.0, "end": 4.0, "gpu": {
			"behavior": "continuous", "rate": 60, "duration": 4.0, "life": 1.2, "velocity": 20, "shape": "glow",
			"size": 10, "blend": 100, "color": "#ffe9a0", "opacity_over_life": [[0, 1], [1, 0]],
			"emitter": {"kind": "ellipse", "width": 60, "height": 20},
			"attach": {"target": "hero", "x": 0.0, "y": -170.0}}})
	return {"duration": 4.0, "layer_order": "free", "tracks": tracks}


func _check_canvas(script: GDScript, label: String) -> void:
	var surface := SubViewport.new()
	surface.size = Vector2i(960, 540)
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(surface)
	var canvas: Control = script.new()
	surface.add_child(canvas)
	canvas.size = Vector2(surface.size)
	canvas.present(_scene())
	var plain_surface := SubViewport.new()
	plain_surface.size = surface.size
	plain_surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(plain_surface)
	var plain: Control = script.new()
	plain_surface.add_child(plain)
	plain.size = Vector2(plain_surface.size)
	var only_hero := _scene()
	only_hero.tracks.pop_back()
	only_hero.tracks.pop_back()
	plain.present(only_hero)
	# ワイプ前（帯の開始 1.0 秒＋ワイプの始まり 0.2 秒より前）：人物はふつうに描かれ、写しは重ならない。
	var aura_free := _scene()
	aura_free.tracks.pop_back()
	canvas.present(aura_free)
	await _draw(canvas, 1.1)
	plain.seek(1.1)
	await RenderingServer.frame_post_draw
	var before := surface.get_texture().get_image()
	var reference := plain_surface.get_texture().get_image()
	_check(canvas.gpu_band_problem("vanish").is_empty(), "%s：立ち絵の帯から粒を作れる %s" % [label, canvas.gpu_band_problem("vanish")])
	_check(before.get_data() == reference.get_data(), "%s：ワイプ前は人物をそのまま描き、写しや粒が重ならない" % label)
	# ワイプが始まった直後：写しが人物の代わりに同じ場所へ描かれる（見た目がほぼ同じ）。
	await _draw(canvas, 1.24)
	plain.seek(1.24)
	await RenderingServer.frame_post_draw
	var swapped := surface.get_texture().get_image()
	var swapped_reference := plain_surface.get_texture().get_image()
	# 足元から粒が出始めるので、まだ粒の無い上半身（頭）で比べる。
	var head := Rect2i(Vector2i(Vector2(855.0 - 140.0, 410.0) * 0.5), Vector2i(140, 60))
	var differ := _differing(swapped.get_region(head), swapped_reference.get_region(head))
	_check(differ < 20, "%s：ワイプの直後は写しが人物の位置に重なる（上半身で違う画素 %d）" % [label, differ])
	# ワイプの途中と後：人物は消え、粒が出ている。
	await _draw(canvas, 1.8)
	var middle := surface.get_texture().get_image()
	plain.seek(1.8)
	await RenderingServer.frame_post_draw
	_check(_differing(middle, plain_surface.get_texture().get_image()) > 200, "%s：ワイプの途中は粒になって形が変わる" % label)
	await _draw(canvas, 3.9)
	var after := surface.get_texture().get_image()
	var hero_center := Vector2i(Vector2(1187.5, 560.0) * 0.5)
	var bg := after.get_pixelv(Vector2i(20, 20))
	_check(after.get_pixelv(hero_center).is_equal_approx(bg), "%s：ワイプの後は人物が残らない" % label)
	_save(before, label + "_1_before")
	_save(swapped, label + "_2_swapped")
	_save(middle, label + "_3_middle")
	_save(after, label + "_4_after")
	# 付いていく帯：人物の頭の上に光が付いて動く。
	canvas.present(_scene())
	await _draw(canvas, 0.8)
	_save(surface.get_texture().get_image(), label + "_5_aura_0.8")
	await _draw(canvas, 3.0)
	var aura_late := surface.get_texture().get_image()
	_save(aura_late, label + "_6_aura_3.0")
	_check(canvas.gpu_band_problem("aura").is_empty(), "%s：付いていく帯に問題が無い" % label)
	var head_late := Vector2i(Vector2(1075.0, 390.0) * 0.5)
	var head_early := Vector2i(Vector2(800.0, 390.0) * 0.5)
	_check(_bright(aura_late, head_late) > _bright(aura_late, head_early) + 0.1,
		"%s：光は人物の今の頭の上にある（%.2f / 置いていかれた所 %.2f）" % [label, _bright(aura_late, head_late), _bright(aura_late, head_early)])
	# 読めないボーンの人物を選んだ帯：帯の問題として出し、他の帯（光）は描き続ける。
	var broken := _scene()
	broken.tracks[1].source = "actor.json"
	canvas.present(broken)
	await _draw(canvas, 2.0)
	_check(canvas.gpu_band_problem("vanish").begins_with("人物の絵を描けません") and canvas.gpu_band_problem("aura").is_empty(),
		"%s：読めない人物は帯の問題として出し、他の帯は描き続ける：%s" % [label, canvas.gpu_band_problem("vanish")])
	surface.free()
	plain_surface.free()


# 発光の範囲がある場面（子画面で描く別経路）でも、人物が消えて粒が描かれる。
func _check_glow_scene() -> void:
	var surface := SubViewport.new()
	surface.size = Vector2i(960, 540)
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(surface)
	var canvas: Control = Canvas.new()
	surface.add_child(canvas)
	canvas.size = Vector2(surface.size)
	var scene := _scene()
	scene.tracks.append({"kind": Cuts.REGION_GLOW, "id": "glow", "start": 0.0, "end": 4.0,
		"region": {"x": 0, "y": 0, "width": 1920, "height": 1080},
		"properties": {"strength": 120.0, "threshold": 60.0, "radius": 24.0, "feather": 0.0}})
	canvas.present(scene)
	await _draw(canvas, 1.1)
	var before := surface.get_texture().get_image()
	await _draw(canvas, 1.8)
	var middle := surface.get_texture().get_image()
	_check(canvas._glow_scene != null and canvas.gpu_band_problem("vanish").is_empty(), "発光の子画面でも帯を作れる")
	_check(_differing(before, middle) > 200, "発光の子画面でも人物が粒になる")
	_save(middle, "glow_3_middle")
	surface.free()


# ボーンの人物と、その人物がワイプで粒にほどける帯。
func _bone_scene(with_band := true) -> Dictionary:
	var tracks: Array = [
		{"kind": "effect", "id": "night", "start": 0.0, "end": 4.0, "properties": {"color": "#18203aff"}},
		{"kind": "portrait", "id": "hero", "start": 0.0, "end": 4.0, "source": BONE,
			"properties": {"x": 960.0, "y": 620.0, "scale": 1.0, "clip": "stuck"}}]
	if with_band:
		var vanish := Presets.make("object_vanish")
		vanish.emitter.target = "hero"
		# 大きい人物なので、調べる画素の間隔を広げる。
		vanish.emitter.step = 4
		vanish.emitter.wipe = {"angle": 0, "start": 0.2, "duration": 1.6, "feather": 0.05}
		tracks.append({"kind": Cuts.GPU_PARTICLE, "id": "vanish", "start": 1.0, "end": 4.0, "gpu": vanish})
	return {"duration": 4.0, "layer_order": "free", "tracks": tracks}


func _stage(script: GDScript, shot: Dictionary) -> Array:
	var surface := SubViewport.new()
	surface.size = Vector2i(960, 540)
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(surface)
	var canvas: Control = script.new()
	surface.add_child(canvas)
	canvas.size = Vector2(surface.size)
	canvas.present(shot)
	return [surface, canvas]


# 人物の絵は別の描き先に描くので、数コマ進めてから見る。
func _settle() -> void:
	for i in 4:
		await RenderingServer.frame_post_draw


func _check_bone(script: GDScript, label: String) -> void:
	var made := _stage(script, _bone_scene())
	var surface: SubViewport = made[0]
	var canvas: Control = made[1]
	var reference_made := _stage(script, _bone_scene(false))
	var plain_surface: SubViewport = reference_made[0]
	var plain: Control = reference_made[1]
	# 途中の時刻へ直接飛んで、止めたままでも人物の絵が出来たら帯が出る。
	canvas.seek(1.24)
	_check(canvas.gpu_band_problem("vanish").is_empty(), "%s：描き上がる前は問題を出さない" % label)
	await _settle()
	var entry: Dictionary = canvas._gpu_bands.get("vanish", {})
	_check(not entry.is_empty() and entry.problem.is_empty() and entry.node.count > 0 and entry.clip.visible,
		"%s：ボーンの人物から粒を作れる %s（%d 粒）" % [label, entry.get("problem", ""), entry.node.count if not entry.is_empty() else 0])
	_check(not entry.is_empty() and entry.wipe.texture != null and entry.wipe.visible, "%s：消えていく写しの絵がある" % label)
	_check(canvas.pixels_settled(), "%s：描き上がりを待つ物が残らない" % label)
	plain.seek(1.24)
	await _settle()
	var swapped := surface.get_texture().get_image()
	var reference := plain_surface.get_texture().get_image()
	# 写しは下から消えていくので、上半分で立ち絵と比べる。
	var upper := Rect2i(0, 0, 960, 250)
	var differ := _differing(swapped.get_region(upper), reference.get_region(upper), 0.06)
	var shown := _differing(reference.get_region(upper), _blank(reference, upper))
	_check(shown > 2000 and differ < shown / 12, "%s：写しが人物と同じ位置・形に重なる（上半分の人物 %d 画素、違い %d）" % [label, shown, differ])
	_save(reference, label + "_0_plain")
	_save(swapped, label + "_1_swapped")
	for at: float in [1.7, 2.1, 2.5, 3.4]:
		await _draw(canvas, at)
		_save(surface.get_texture().get_image(), label + "_2_%.1f" % at)
	surface.free()
	plain_surface.free()


# 背景の色だけで塗った絵（人物の画素数を数えるのに使う）。
func _blank(image: Image, region: Rect2i) -> Image:
	var blank := Image.create(region.size.x, region.size.y, false, image.get_format())
	blank.fill(image.get_pixel(2, 2))
	return blank


func _check_bone_glow() -> void:
	var scene := _bone_scene()
	scene.tracks.append(_glow_track())
	var made := _stage(Canvas, scene)
	var surface: SubViewport = made[0]
	var canvas: Control = made[1]
	canvas.seek(1.8)
	await _settle()
	var child: Control = canvas._glow_scene.get_child(0) if canvas._glow_scene != null else null
	var entry: Dictionary = child._gpu_bands.get("vanish", {}) if child != null else {}
	_check(not entry.is_empty() and entry.problem.is_empty() and entry.node.count > 0 and entry.clip.visible,
		"ボーン：発光の子画面でも粒を作れる")
	var paused := surface.get_texture().get_image()
	# 時刻を動かして戻せば発光は必ず掛け直される。止めたまま描き上がった絵も、これと同じになる。
	await _draw(canvas, 1.75)
	await _draw(canvas, 1.8)
	await _settle()
	var redrawn := surface.get_texture().get_image()
	var lit := 0
	for y in paused.get_height():
		for x in paused.get_width():
			if paused.get_pixel(x, y).get_luminance() > paused.get_pixel(2, 2).get_luminance() + 0.2:
				lit += 1
	var differ := _differing(paused, redrawn, 0.08)
	_check(lit > 500 and differ < lit / 10, "ボーン：止めたままでも発光の絵に粒の明るさが出る（明るい画素 %d、描き直しとの違い %d）" % [lit, differ])
	_save(paused, "bone_glow_1.8")
	surface.free()


func _glow_track() -> Dictionary:
	return {"kind": Cuts.REGION_GLOW, "id": "glow", "start": 0.0, "end": 4.0,
		"region": {"x": 0, "y": 0, "width": 1920, "height": 1080},
		"properties": {"strength": 120.0, "threshold": 60.0, "radius": 24.0, "feather": 0.0}}


# ワイプ開始0秒でも、絵が描き上がる前のコマは立ち絵が見えている。開き直しても絵の覚えは残る。
func _check_first_frame() -> void:
	var shot := _bone_scene()
	shot.tracks[2].gpu.emitter.wipe.start = 0.0
	var made := _stage(Canvas, shot)
	var surface: SubViewport = made[0]
	var canvas: Control = made[1]
	var reference_made := _stage(Canvas, _bone_scene(false))
	var plain_surface: SubViewport = reference_made[0]
	var plain: Control = reference_made[1]
	plain.seek(1.0)
	canvas.seek(1.0)
	_check(_hero_opacity(canvas) == 1.0 and not canvas.pixels_settled(), "ワイプ0秒：描き上がる前は立ち絵を消さない")
	await RenderingServer.frame_post_draw
	var first := surface.get_texture().get_image()
	var reference := plain_surface.get_texture().get_image()
	var differ := _differing(first, reference, 0.06)
	_check(differ < 200, "ワイプ0秒：最初のコマに人物が見えている（違う画素 %d）" % differ)
	await _settle()
	_check(_hero_opacity(canvas) == 0.0 and canvas._gpu_bands.vanish.clip.visible, "ワイプ0秒：描き上がったら立ち絵の代わりに帯を出す")
	canvas.present(shot)
	canvas.seek(1.0)
	_check(_hero_opacity(canvas) == 0.0 and canvas.pixels_settled(), "開き直しても同じ人物の絵は描き直さない")
	surface.free()
	plain_surface.free()


# 写しを作れない人物（画素が多すぎる・絵が 4096 画素を超える）は、帯の終了後も消さない。
func _check_unusable() -> void:
	var path := "user://gpu_particle_wide.png"
	var wide := Image.create(4200, 16, false, Image.FORMAT_RGBA8)
	wide.fill(Color.WHITE)
	wide.save_png(path)
	var big := _bone_scene()
	big.tracks[2].gpu.emitter.step = 1
	var too_wide := _scene()
	too_wide.tracks[1].source = path
	for case: Array in [["画素が多すぎるボーンの人物", big], ["大きすぎる一枚絵", too_wide]]:
		var made := _stage(Canvas, case[1])
		var canvas: Control = made[1]
		canvas.seek(1.8)
		await _settle()
		var problem: String = canvas.gpu_band_problem("vanish")
		_check(not problem.is_empty() and _hero_opacity(canvas) == 1.0, "%s：帯に問題があれば立ち絵を残す：%s" % [case[0], problem])
		if case[1] == big:
			big.tracks[2].end = 2.0
			canvas.present(big)
			canvas.seek(3.0)
			await _settle()
			_check(_hero_opacity(canvas) == 1.0, "%s：帯の終了後も立ち絵を残す" % case[0])
		made[0].free()
	DirAccess.remove_absolute(path)


func _hero_opacity(canvas: Control) -> float:
	for portrait: Dictionary in canvas._pose.portraits:
		if portrait.id == "hero":
			return float(portrait.pose.opacity)
	return -1.0


# 1コマだけ描く道（書き出し）でも、人物の絵を待ってから写し取る。
func _check_bone_export() -> void:
	var board := BoardStub.new()
	root.add_child(board)
	board._canvas = StubCanvas.new()
	board._canvas.shot = _bone_scene()
	board.add_child(board._canvas)
	var exported: Image = await FrameRender.render(board, 1.8)
	board._canvas.shot = _bone_scene(false)
	var plain: Image = await FrameRender.render(board, 1.8)
	_check(exported != null and plain != null and _differing(exported, plain) > 2000, "ボーン：書き出しの最初の1コマから粒が出る")
	if exported != null:
		_save(exported, "bone_export_1.8")
	board.free()


# 合格試験4：右パネルで「舞台の物（帯）」と付ける先を選ぶと保存される。見本は target 空で「帯を選んでください」。
func _check_panel() -> void:
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scene := _scene(false)
	scene.tracks.append({"kind": Cuts.GPU_PARTICLE, "id": "dust", "start": 0.0, "end": 4.0,
		"gpu": {"behavior": "explode", "count": 20}})
	editor.edit_shot(scene)
	editor.select_track(_index(editor, "dust"))
	# 右パネルの「素材と時間」を開いて、GPU粒子の設定を出す。
	editor._settings_open = true
	editor._rebuild()
	await process_frame
	var kinds := editor.find_child("GpuSource", true, false) as OptionButton
	var target := editor.find_child("GpuObjectTarget", true, false) as OptionButton
	var follow := editor.find_child("GpuAttachTarget", true, false) as OptionButton
	var follow_y := editor.find_child("GpuAttachY", true, false) as SpinBox
	var apply := editor.find_child("GpuApply", true, false) as Button
	if not _check(kinds != null and target != null and follow != null and follow_y != null and apply != null,
			"右パネルに発生源の帯と付いていく先の欄がある %s" % str([kinds, target, follow, follow_y, apply])):
		editor.free()
		return
	_check(not target.visible, "点の発生源では帯を選ぶ欄を隠す")
	var object_index := _item(kinds, "舞台の物（帯）")
	kinds.select(object_index)
	kinds.item_selected.emit(object_index)
	_check(target.visible, "「舞台の物（帯）」を選ぶと帯を選ぶ欄が出る")
	var hero_index := _item(target, "段")
	_check(hero_index > 0 and target.get_item_text(hero_index).contains("段"), "帯の一覧は段の番号と名前：" + target.get_item_text(maxi(hero_index, 0)))
	target.select(hero_index)
	target.item_selected.emit(hero_index)
	var follow_index := _item(follow, "段")
	follow.select(follow_index)
	follow.item_selected.emit(follow_index)
	follow_y.value = -30.0
	apply.pressed.emit()
	var gpu: Dictionary = editor.shot.tracks[_index(editor, "dust")].gpu
	_check(gpu.emitter.get("kind") == "object" and gpu.emitter.get("target") == "hero"
		and gpu.get("attach", {}).get("target") == "hero" and float(gpu.attach.get("y", 0.0)) == -30.0,
		"選んだ発生源の帯と付いていく先が保存される：%s / %s" % [str(gpu.emitter), str(gpu.get("attach"))])
	_check(Cuts.validate(editor.shot).is_empty(), "保存した台本が検査を通る")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(editor.shot))
	_check(Cuts.validate(saved).is_empty() and saved.tracks[_index(editor, "dust")].gpu.emitter.target == "hero", "JSONで開き直しても残る")
	# 使われている立ち絵は消せない（参照切れを防ぐ）。
	var count: int = editor.shot.tracks.size()
	editor._remove_track_at(_index(editor, "hero"))
	_check(editor.shot.tracks.size() == count, "GPU粒子の帯が使っている立ち絵は外せない")
	# 見本「消える：人物が粒になる（ワイプ）」は target 空で、選んでくださいの問題を出す。
	editor.select_track(_index(editor, "dust"))
	await process_frame
	var preset := editor.find_child("GpuPreset", true, false) as OptionButton
	var preset_index := _item(preset, "人物が粒になる")
	preset.select(preset_index)
	preset.item_selected.emit(preset_index)
	(editor.find_child("GpuPresetApply", true, false) as Button).pressed.emit()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var warning := editor.find_child("GpuProblem", true, false) as Label
	_check(editor.shot.tracks[_index(editor, "dust")].gpu.emitter.get("target") == "" and warning != null and warning.text.contains("帯を選んでください"),
		"見本を使うと帯を選ぶよう問題を出す：%s" % (warning.text if warning != null else ""))
	editor.free()


# 編集中の台本で、ID の帯が何番目か（開くと段の順に並び替わる）。
func _index(editor: Control, id: String) -> int:
	for i in editor.shot.tracks.size():
		if editor.shot.tracks[i].id == id:
			return i
	return -1


# 文字を含む最初の項目の番号。
func _item(options: OptionButton, text: String) -> int:
	for i in options.item_count:
		if options.get_item_text(i).contains(text):
			return i
	return -1


func _draw(canvas: Control, at: float) -> void:
	canvas.seek(at)
	await RenderingServer.frame_post_draw


# 2枚の絵で色が違う画素の数。tolerance を渡すと、描き直しの丸めほどの小さな差は数えない。
func _differing(a: Image, b: Image, tolerance := 0.0) -> int:
	var count := 0
	for y in a.get_height():
		for x in a.get_width():
			var first := a.get_pixel(x, y)
			var second := b.get_pixel(x, y)
			if tolerance > 0.0:
				if maxf(absf(first.r - second.r), maxf(absf(first.g - second.g), absf(first.b - second.b))) > tolerance:
					count += 1
			elif not first.is_equal_approx(second):
				count += 1
	return count


# 点のまわり（9×9）の一番明るい値。
func _bright(image: Image, at: Vector2i) -> float:
	var best := 0.0
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var p := (at + Vector2i(dx, dy)).clamp(Vector2i.ZERO, image.get_size() - Vector2i.ONE)
			best = maxf(best, image.get_pixelv(p).get_luminance())
	return best


func _save(image: Image, label: String) -> void:
	if not _out.is_empty():
		image.save_png(_out.path_join(label.replace("：", "_") + ".png"))


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
