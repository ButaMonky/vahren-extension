# GPU粒子の「力の場」（引き寄せ・渦・押し出し）の検査と、位置の式を確かめる。
# 画面なしでは CPU 側（子の粒の位置に使う式）を確かめ、画面つきではシェーダーの描いた位置とも比べる。
extends SceneTree

const Gpu := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const Presets := preload("res://scripts/strategy/cutscene_gpu_presets.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const ORIGIN := Vector2(320, 210)
var surface: SubViewport
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_validation()
	_motion()
	_presets_and_children()
	if DisplayServer.get_name() != "headless":
		await _drawn()
		await _panel()
	print("check_gpu_particle_forces: %d 件成功 / %d 件失敗" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _force(kind: String, strength: float, extra := {}) -> Dictionary:
	var out := {"kind": kind, "x": 0.0, "y": 0.0, "strength": strength, "radius": 0.0, "pull": 0.0}
	out.merge(extra, true)
	return out


func _validation() -> void:
	var good := [[_force("attract", 2.0)], [_force("vortex", -180.0, {"pull": 1.0})], [_force("repel", 100000.0, {"radius": 100000.0})],
		[_force("attract", 1.0), _force("vortex", 1.0), _force("repel", 1.0), _force("attract", -1.0)], [{"kind": "attract"}], []]
	for forces: Array in good:
		_check(Gpu.validate({"forces": forces}).is_empty(), "正しい力の場を通す %s：%s" % [forces, Gpu.validate({"forces": forces})])
	var four: Array = good[3].duplicate()
	four.append(_force("attract", 1.0))
	var bad := [four, [1], [{}], [_force("gravity", 1.0)], [_force("attract", 100001.0)], [_force("attract", -100001.0)],
		[_force("attract", 1.0, {"radius": -1.0})], [_force("attract", 1.0, {"radius": 100001.0})],
		[_force("vortex", 1.0, {"pull": -0.1})], [_force("vortex", 1.0, {"pull": 1000.1})],
		[_force("attract", 1.0, {"x": "1"})], [_force("attract", 1.0, {"speed": 1.0})], [_force("attract", NAN)]]
	for forces: Array in bad:
		_check(not Gpu.validate({"forces": forces}).is_empty(), "誤った力の場を拒否 %s" % [forces])
	_check(not Gpu.validate({"forces": {}}).is_empty(), "配列でない力の場を拒否")
	_check(Gpu.validate({"children": {"mode": "trail", "forces": [_force("attract", 1.0)]}}).is_empty(), "子の粒にも力の場を書ける")
	_check(not Gpu.validate({"children": {"mode": "trail", "forces": [_force("no", 1.0)]}}).is_empty(), "子の粒の誤りを拒否")


# 1粒を右へ飛ばし、CPU 側の式で位置を追う。
func _positions(forces: Array, times: Array, extra := {}) -> Array:
	var settings := {"behavior": "explode", "count": 1, "velocity": 100.0, "life": 10.0, "direction": "directional",
		"angle": 90.0, "spread": 0.0, "forces": forces}
	settings.merge(extra, true)
	var node := Gpu.new()
	_check(node.setup(settings).is_empty(), "粒を作れる %s" % [forces])
	var out := []
	for at: float in times:
		out.append(node._parent_state(node._births[0], at)[0])
	node.free()
	return out


func _motion() -> void:
	var times := [0.5, 1.0, 2.0]
	var free := _positions([], times)
	_check(free[2].is_equal_approx(Vector2(200, 0)), "力の場が無い時は従来の位置 %s" % free[2])
	_check(_positions([_force("attract", 0.0), _force("vortex", 0.0), _force("repel", 0.0)], times) == free, "強さ 0 は位置を変えない")
	var pulled := _positions([_force("attract", 1.0)], times)
	for i in times.size():
		_check(pulled[i].is_equal_approx(free[i] * exp(-times[i])), "引き寄せの式 %.1f秒" % times[i])
	_check(pulled[2].length() / free[2].length() < pulled[1].length() / free[1].length(), "引き寄せは時間とともに中心へ近づく")
	var pushed := _positions([_force("repel", 1.0)], times)
	for i in times.size():
		_check(pushed[i].is_equal_approx(free[i] * (1.0 + times[i])), "押し出しの式 %.1f秒" % times[i])
	var turned := _positions([_force("vortex", 90.0)], times)
	for i in times.size():
		_check(is_equal_approx(turned[i].length(), free[i].length()), "渦は中心からの距離を保つ %.1f秒" % times[i])
		_check(is_equal_approx(turned[i].angle(), deg_to_rad(90.0 * times[i])) or absf(wrapf(turned[i].angle() - deg_to_rad(90.0 * times[i]), -PI, PI)) < 0.001,
			"渦は時計回りに角度が進む %.1f秒 %s" % [times[i], turned[i]])
	var sucked := _positions([_force("vortex", 90.0, {"pull": 1.0})], times)
	for i in times.size():
		_check(is_equal_approx(sucked[i].length(), free[i].length() * exp(-times[i])), "吸い込みで中心へ寄る %.1f秒" % times[i])
	_check(_positions([_force("attract", 5.0, {"x": 1000.0, "radius": 200.0})], times) == free, "範囲の外は効かない")
	var inside := _positions([_force("attract", 1.0, {"radius": 1000.0})], times)
	_check(inside == pulled, "範囲の内側は全部効く")
	var edge := _positions([_force("attract", 1.0, {"radius": 150.0})], [1.0], {"sphere_feather": 100.0})
	_check(edge[0].x > free[1].x * exp(-1.0) and edge[0].x < free[1].x, "縁はなめらかに弱まる %s" % edge[0])
	var centered := _positions([_force("attract", 1.0, {"x": 50.0, "y": 20.0})], [1.0])
	_check(centered[0].is_equal_approx(Vector2(50, 20) + (free[1] - Vector2(50, 20)) * exp(-1.0)), "中心の位置を使う")
	var huge: Vector2 = _positions([_force("attract", -100000.0)], [2.0])[0]
	_check(huge.is_finite(), "大きな負の強さでも無限大にならない")


func _presets_and_children() -> void:
	for id: String in ["magic_vortex", "magic_gather"]:
		var settings := Presets.make(id)
		_check(Gpu.validate(settings).is_empty() and Presets.LABELS.has(id), "見本 %s" % id)
		var node := Gpu.new()
		_check(node.setup(settings).is_empty() and node.count > 0, "見本 %s の粒を作れる" % id)
		var start := 0.0
		var finish := 0.0
		for parent: Array in node._births:
			start += (parent[0] as Vector2).length()
			finish += (node._parent_state(parent, float(parent[3]))[0] as Vector2).length()
		_check(finish < start * 0.3, "見本 %s は中心へ集まる %.0f → %.0f" % [id, start / node.count, finish / node.count])
		node.free()
	var child := Gpu.new()
	var made := child.setup({"behavior": "explode", "count": 1, "forces": [_force("vortex", 90.0)], "sphere_feather": 25.0,
		"children": {"mode": "trail", "rate": 2, "life": 0.5}})
	_check(made.is_empty() and child._children.config.forces.size() == 1
		and child._children.config.sphere_feather == 25.0, "子の粒に親の力の場を引き継ぐ")
	child.free()


# シェーダーが描いた位置が、CPU 側の式と一致する。
func _drawn() -> void:
	surface = SubViewport.new()
	surface.size = Vector2i(640, 420)
	surface.transparent_bg = true
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(surface)
	var cases := {
		"引き寄せ": [_force("attract", 1.3, {"x": 20.0, "y": 90.0})],
		"渦と吸い込み": [_force("vortex", 110.0, {"pull": 0.4})],
		"押し出し": [_force("repel", 0.5, {"y": -40.0})],
		"範囲の縁": [_force("attract", 2.0, {"radius": 160.0, "y": 30.0})],
		"重ねがけ": [_force("vortex", -90.0), _force("repel", 0.6, {"x": 40.0}), _force("attract", 0.5, {"y": 60.0})]}
	for title: String in cases:
		var node := Gpu.new()
		surface.add_child(node)
		node.position = ORIGIN
		node.setup({"behavior": "explode", "count": 1, "velocity": 100.0, "life": 10.0, "direction": "directional",
			"angle": 90.0, "spread": 0.0, "size": 8.0, "color": "#ff0000", "forces": cases[title]})
		for at: float in [0.5, 1.2]:
			node.set_time(at)
			await process_frame
			await RenderingServer.frame_post_draw
			var seen := _center(surface.get_texture().get_image())
			var expected: Vector2 = ORIGIN + node._parent_state(node._births[0], at)[0]
			_check(seen.distance_to(expected) < 2.0, "%s %.1f秒の描画位置 %s 式 %s" % [title, at, seen, expected])
		node.free()
	surface.free()


func _center(image: Image) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.5:
				sum += Vector2(x + 0.5, y + 0.5)
				count += 1
	return sum / count if count > 0 else Vector2(-1000, -1000)


# 右の欄で足して消して「反映」すると台本に入り、使わない帯には項目が増えない。
func _panel() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.edit_shot({"duration": 4.0, "tracks": []})
	editor.add_track(Cuts.GPU_PARTICLE)
	await process_frame
	(editor.find_child("GpuApply", true, false) as Button).pressed.emit()
	await process_frame
	_check(not editor.shot.tracks[0].gpu.has("forces"), "使わない帯に力の場の項目を足さない")
	var add := editor.find_child("GpuForceAdd", true, false) as Button
	_check(add != null, "力の場を足すボタン")
	if add != null:
		for i in 4:
			add.pressed.emit()
		_check(add.disabled, "4つで足せなくなる")
		(editor.find_child("GpuForceRemove3", true, false) as Button).pressed.emit()
		(editor.find_child("GpuForceRemove2", true, false) as Button).pressed.emit()
		(editor.find_child("GpuForceRemove1", true, false) as Button).pressed.emit()
		var kind := editor.find_child("GpuForceKind0", true, false) as OptionButton
		kind.select(1)
		kind.item_selected.emit(1)
		(editor.find_child("GpuForceStrength0", true, false) as SpinBox).value = 120.0
		(editor.find_child("GpuForcePull0", true, false) as SpinBox).value = 0.5
		_check(not editor.shot.tracks[0].gpu.has("forces"), "反映までは台本を変えない")
		(editor.find_child("GpuApply", true, false) as Button).pressed.emit()
		var forces: Array = editor.shot.tracks[0].gpu.get("forces", [])
		_check(forces.size() == 1 and forces[0].kind == "vortex" and forces[0].strength == 120.0 and forces[0].pull == 0.5,
			"反映で力の場が入る %s" % [forces])
		_check(Cuts.validate(editor.shot).is_empty(), "反映した台本が検査を通る")
	editor.free()
