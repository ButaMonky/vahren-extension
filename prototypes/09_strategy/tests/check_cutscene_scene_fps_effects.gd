# #1563：振動・弾む・点滅などコマで数える効果を、AviUtl2 と同じくシーンのフレームレートで数える。
# フレームレートを設定していないシーンは今までどおり 1 秒 60 コマ。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Alpha := preload("res://scripts/strategy/cutscene_object_alpha_effects.gd")
const Moves := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_quake()
	_blink()
	_motion_blur()
	_custom_blink()
	print("シーンのフレームレートで数える効果　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _effect(title: String, values := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(values, true)
	return item


func _shot(rate: Variant, effects: Array) -> Dictionary:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [{"id": "a", "kind": "portrait", "layer": 1, "source": "a.png",
		"start": 0.0, "end": 2.0, "properties": {"x": 960.0, "y": 540.0, "scale": 1.0}, "attached_effects": effects}]}
	if rate != null:
		shot.scene_settings = {"width": "1920", "height": "1080", "rate": str(rate)}
	return shot


func _where(shot: Dictionary, at: float) -> Vector2:
	var pose: Dictionary = Cuts.sample(shot, at).portraits[0].pose
	return Vector2(float(pose.x), float(pose.y))


# 振動（周期1コマ）：同じコマの間は同じ位置、次のコマで動く。0.5秒と0.52秒は 60fps では別のコマ、30fps では同じコマ。
func _quake() -> void:
	var quake := _effect("振動", {"effect_68_04": 1.0})
	var plain := _shot(null, [quake])
	_check(_where(plain, 0.5) != _where(plain, 0.52), "フレームレート未設定は60コマで数える（0.5秒と0.52秒は別のコマ）")
	var slow := _shot(30, [quake])
	_check(_where(slow, 0.5) == _where(slow, 0.52), "30fps のシーンは30コマで数える（0.5秒と0.52秒は同じコマ）")
	_check(_where(slow, 0.5) != _where(slow, 0.54), "30fps のシーンでも次のコマでは動く")
	_check(Moves.scene_fps({}) == 60.0 and Moves.scene_fps(slow) == 30.0, "シーンのフレームレートを読む")


# 点滅：採時の結果にシーンのフレームレートを入れ、描く側がそれで数える。
func _blink() -> void:
	var blink := _effect("点滅")
	var plain := Cuts.sample(_shot(null, [blink]), 0.5)
	_check(not plain.has("scene_fps"), "60fps のシーンは今までと同じ結果（フレームレートの欄を足さない）")
	var slow := Cuts.sample(_shot(24, [blink]), 0.5)
	_check(float(slow.get("scene_fps", 0.0)) == 24.0, "24fps のシーンは採時の結果にフレームレートが入る")
	# 速さ 10・表示時間 50％：60fps は 6 コマ周期（0.1秒）、24fps は 2 コマ周期（約0.083秒）で、消える時刻が違う。
	var at := 0.07
	var sixty := Alpha.blink(10.0, 50.0, 0.0, 0.0, at, 60.0)
	var twenty_four := Alpha.blink(10.0, 50.0, 0.0, 0.0, at, 24.0)
	_check(sixty != twenty_four, "点滅の周期はフレームレートで変わる")
	var probe := _shot(60, [_effect("点滅", {"effect_75_01": 10.0})])
	var when := -1.0
	for step in 100:
		var t := step / 100.0
		if Alpha.factor(probe.tracks[0], t, null, 24.0) != Alpha.factor(probe.tracks[0], t, null, 60.0):
			when = t
			break
	_check(when >= 0.0, "24fps と 60fps で点滅の見え方が違う時刻がある")
	for fps: float in [24.0, 60.0]:
		var shot := _shot(fps, [_effect("点滅", {"effect_75_01": 10.0})])
		var frame := {"time": when, "pose": Cuts.sample(shot, when)}
		Alpha.apply(frame)
		var shown := float(frame.pose.portraits[0].pose.opacity)
		_check(is_equal_approx(shown, Alpha.factor(shot.tracks[0], when, null, fps)), "%dfps の点滅を描く側で数える" % fps)


# モーションブラーの間隔（コマ数）もシーンのコマ。
func _motion_blur() -> void:
	var shot := _shot(30, [_effect("モーションブラー", {"filter_15_01": 3.0, "filter_15_02": 1.0})])
	shot.tracks[0].keys = {"x": [[0.0, 0.0, "linear"], [2.0, 2000.0]]}
	var frame: Dictionary = Cuts.sample(shot, 1.0).portraits[0]
	var ghosts: Array = frame.get("trails", [])
	# 3コマ前は 30fps で 0.1秒前（60fps なら 0.05秒前）。
	_check(ghosts.size() == 1 and is_equal_approx(float(ghosts[0].pose.x), 900.0),
		"モーションブラーの間隔をシーンのコマで数える %s" % [ghosts.map(func(g: Dictionary) -> float: return float(g.pose.x))])


# カスタムオブジェクト（レンズフレアのちらつき）も、シーンのコマで乱数を変える。
func _custom_blink() -> void:
	var Draw := preload("res://scripts/strategy/cutscene_custom_draw.gd")
	_check(Draw._blink(1.0, 0.5, 7, 30.0) == Draw._blink(1.0, 0.52, 7, 30.0), "30fps のちらつきは同じコマで変わらない")
	_check(Draw._blink(1.0, 0.52, 7) == Draw._blink(1.0, 0.52, 7, 60.0), "フレームレートを渡さないときは今までどおり60コマ")
