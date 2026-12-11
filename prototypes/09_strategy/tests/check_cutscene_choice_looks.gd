# 選択画面の帯（choice）段階C：ふつう→カーソル→選んだ の見た目の移り変わりを確かめる。
# 0.05秒後が補間どおり・duration 0 で即・途中で外して連続・飛ぶ時刻＝止まった時刻＋selected.duration・保存の検査。
extends SceneTree

const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const Play := preload("res://scripts/strategy/cutscene_choice_play.gd")
const Keys := preload("res://scripts/keyframes.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_blend()
	_motion()
	_selected_wait()
	_validation()
	await _canvas()
	print("選択画面の3つの見た目　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func _track(hover_duration := 0.1, easing := "linear") -> Dictionary:
	var a := Choice.default_item(0, 2, "a", "あ")
	var b := Choice.default_item(1, 2, "b", "い")
	for item: Dictionary in [a, b]:
		item.looks.normal.merge({"x": 100.0, "scale": 1.0, "opacity": 0.5, "color": "#ffffffff", "rotation": 0.0}, true)
		item.looks.hover.merge({"x": 200.0, "scale": 2.0, "opacity": 1.0, "color": "#000000ff", "rotation": 90.0,
			"easing": easing, "duration": hover_duration}, true)
	return {"id": "c1", "kind": "choice", "layer": 1, "start": 0.0, "end": 1.0, "properties": {}, "keys": {}, "items": [a, b]}


func _names(first: String, second := "normal") -> Array[String]:
	var names: Array[String] = [first, second]
	return names


func _blend() -> void:
	var look := Choice.LOOK_DEFAULTS
	var a: Dictionary = look.normal.merged({"x": 0.0, "color": "#000000ff"}, true)
	var b: Dictionary = look.hover.merged({"x": 100.0, "color": "#ffffffff"}, true)
	var half := Play.Motion.blend_look(a, b, "linear", 0.5)
	_check(is_equal_approx(float(half.x), 50.0) and half.color == "#808080ff", "linear の半分は真ん中：%s %s" % [half.x, half.color])
	var eased := Play.Motion.blend_look(a, b, "in", 0.5)
	_check(is_equal_approx(float(eased.x), 100.0 * Keys.ease_t("in", 0.5)), "補間名どおりの進み方")
	_check(is_equal_approx(float(Play.Motion.blend_look(a, b, "step", 0.99).x), 0.0), "step は最後まで変わらない")
	_check(is_equal_approx(float(Play.Motion.blend_look(a, b, "step", 1.0).x), 100.0), "step は終わりで一度に変わる")


func _motion() -> void:
	var track := _track(0.1)
	var motion := Play.Motion.new(track)
	_check(is_equal_approx(float(motion.shown[0].x), 100.0), "初めはふつうの見た目")
	motion.retarget(_names("hover"))
	motion.advance(0.05)
	_check(is_equal_approx(float(motion.shown[0].x), 150.0) and is_equal_approx(float(motion.shown[0].scale), 1.5)
		and is_equal_approx(float(motion.shown[0].rotation), 45.0), "0.05秒後は半分（x=%s）" % motion.shown[0].x)
	_check(is_equal_approx(float(motion.shown[1].x), 100.0), "ほかの項目は動かない")
	_check(motion.is_moving(), "途中は動いている")
	# 途中で外す：その時点（x=150）から ふつうへ戻る。跳ばない。
	motion.retarget(_names("normal"))
	_check(is_equal_approx(float(motion.shown[0].x), 150.0), "途中で外しても値が跳ばない")
	motion.advance(0.05)
	var back_time := float(track.items[0].looks.normal.duration)
	var expect := lerpf(150.0, 100.0, Keys.ease_t("out", 0.05 / back_time))
	_check(is_equal_approx(float(motion.shown[0].x), expect), "戻りは「ふつう」の補間と時間で、途中の値から：%s / %s" % [motion.shown[0].x, expect])
	motion.advance(1.0)
	_check(is_equal_approx(float(motion.shown[0].x), 100.0) and not motion.is_moving(), "終わればふつうに戻る")
	# duration 0 は即
	var instant := Play.Motion.new(_track(0.0))
	instant.retarget(_names("hover"))
	_check(is_equal_approx(float(instant.shown[0].x), 200.0), "duration 0 は即その見た目")
	# 補間の曲がり方が出る
	var curved := Play.Motion.new(_track(0.1, "in"))
	curved.retarget(_names("hover"))
	curved.advance(0.05)
	_check(is_equal_approx(float(curved.shown[0].x), 100.0 + 100.0 * Keys.ease_t("in", 0.5)), "easing in の0.05秒後")
	# 同じ目標への再指定は始め直さない
	curved.retarget(_names("hover"))
	_check(is_equal_approx(curved.elapsed[0], 0.05), "同じ見た目への指定では進みが戻らない")


func _selected_wait() -> void:
	var track := _track()
	track.items[1].looks.selected.duration = 0.4
	_check(is_equal_approx(Play.selected_seconds(track, 1), 0.4), "飛ぶまでの待ち＝selected.duration")
	track.items[0].looks.erase("selected")
	_check(is_equal_approx(Play.selected_seconds(track, 0), 0.25), "selected が無ければ既定の秒")


func _validation() -> void:
	var track := _track()
	_check(Choice.problem(track, []).is_empty(), "正しい3つの見た目は通る")
	track.items[0].looks.hover.duration = 6.0
	_check(not Choice.problem(track, []).is_empty(), "duration が範囲外なら失敗")
	track.items[0].looks.hover.duration = 0.1
	track.items[0].looks.hover.easing = "bounce"
	_check(not Choice.problem(track, []).is_empty(), "補間名の誤りで失敗")


# 画面の部品で：カーソルを置くと時間とともに hover へ近づき、外すと戻る。
func _canvas() -> void:
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.size = Vector2(1920, 1080)
	var track := _track(0.1)
	canvas.present({"duration": 2.0, "tracks": [track], "markers": []})
	await process_frame
	canvas.seek(0.5, false)
	await process_frame
	canvas.set_choice_state({"track": "c1", "cursor": 0, "selected": -1})
	var start: Dictionary = canvas.choice_look(track, 0)
	_check(is_equal_approx(float(start.x), 100.0), "カーソルを置いた瞬間はまだふつう（x=%s）" % start.x)
	canvas.advance_choice(0.05)
	_check(is_equal_approx(float(canvas.choice_look(track, 0).x), 150.0), "0.05秒後は途中")
	canvas.set_choice_state({"track": "c1", "cursor": 1, "selected": -1})
	_check(is_equal_approx(float(canvas.choice_look(track, 0).x), 150.0), "外した瞬間は跳ばない")
	canvas.advance_choice(1.0)
	_check(is_equal_approx(float(canvas.choice_look(track, 0).x), 100.0) and is_equal_approx(float(canvas.choice_look(track, 1).x), 200.0), "充分たてば行き着く")
	canvas.set_choice_state({})
	_check(is_equal_approx(float(canvas.choice_look(track, 1).x), 100.0), "終われば全部ふつう")
	canvas.queue_free()


func _check(ok: bool, description: String) -> void:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + description)
