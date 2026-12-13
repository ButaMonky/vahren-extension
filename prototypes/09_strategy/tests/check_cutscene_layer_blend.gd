# 立ち絵と子の演出で、合成方法が保存と時刻評価を通じて残ることを調べる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _passes := 0
var _fails := 0


# 台本を保存前後の両方で評価し、他の種類の帯には合成方法を許さない。
func _initialize() -> void:
	var portrait := {"id":"portrait", "kind":"portrait", "start":0.0, "end":2.0}
	var nested := {"id":"nested", "kind":"composition", "start":0.0, "end":2.0,
		"shot":{"duration":2.0, "tracks":[]}}
	var shot := {"duration":2.0, "tracks":[portrait, nested]}
	var old := Cuts.sample(shot, 1.0)
	_check(Cuts.validate(shot).is_empty() and old.portraits[0].get("blend", "normal") == "normal"
		and old.compositions[0].get("blend", "normal") == "normal", "旧作の合成は通常")
	for mode: String in ["normal", "add", "multiply", "screen"]:
		portrait.blend = mode
		nested.blend = mode
		var copy: Dictionary = JSON.parse_string(JSON.stringify(shot))
		var pose := Cuts.sample(copy, 1.0)
		_check(Cuts.validate(copy).is_empty() and pose.portraits[0].get("blend") == mode
			and pose.compositions[0].get("blend") == mode, "読み直した合成 " + mode)
	portrait.blend = 1
	_check(not Cuts.validate(shot).is_empty(), "数値の合成指定は拒む")
	portrait.blend = "wrong"
	_check(not Cuts.validate(shot).is_empty(), "未知の合成指定は拒む")
	portrait.blend = "multiply"
	# 標準描画（#1563 O8）で、テキストも合成モードを持てる。
	portrait.kind = "text"
	_check(Cuts.validate(shot).is_empty(), "字幕にも合成モードを指定できる")
	print("演出の合成　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 失敗した箇所だけ表示する。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passes += 1
	else:
		_fails += 1
		print("NG: " + label)
