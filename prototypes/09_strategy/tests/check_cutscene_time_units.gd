# 秒とフレームの変換・読み取り・表示と、本文の <w30f> を確かめる。
extends SceneTree

const Units := preload("res://scripts/strategy/cutscene_time_units.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_convert()
	_parse()
	_label()
	_wait_tag()
	print("演出の時間の単位　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func check(condition: bool, label: String) -> void:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("失敗：", label)


func _convert() -> void:
	check(Units.to_frames(1.5) == 90, "1.5秒は90フレーム")
	check(is_equal_approx(Units.from_frames(90), 1.5), "90フレームは1.5秒")
	check(is_equal_approx(Units.from_frames(1), 1.0 / 60.0), "1フレームは1/60秒")
	check(Units.to_frames(0.0) == 0 and Units.to_frames(Units.from_frames(37)) == 37, "往復で変わらない")
	check(Units.to_frames(0.01) == 1 and Units.to_frames(0.008) == 0, "割り切れない値は四捨五入")


func _parse() -> void:
	check(is_equal_approx(Units.parse("1.5"), 1.5), "\"1.5\" は1.5秒")
	check(is_equal_approx(Units.parse("1.5秒"), 1.5), "\"1.5秒\"")
	check(is_equal_approx(Units.parse(" 1.5 秒 "), 1.5), "空白は無視")
	check(is_equal_approx(Units.parse("90f"), 1.5), "\"90f\" は1.5秒")
	check(is_equal_approx(Units.parse("90フレーム"), 1.5), "\"90フレーム\"")
	check(is_nan(Units.parse("abc")), "\"abc\" は NAN")
	check(is_nan(Units.parse("")), "空は NAN")
	check(is_nan(Units.parse("1.5f")), "小数のフレームは NAN")
	check(is_nan(Units.parse("f")), "数のないフレームは NAN")
	check(is_nan(Units.parse("nan")) and is_nan(Units.parse("inf")), "nan・inf は NAN")


func _label() -> void:
	check(Units.label(1.5) == "90f（1.50秒）", "割り切れる値の表示")
	check(Units.label(0.01) == "約1f（0.01秒）", "0.01秒は「約1f」")
	check(Units.label(0.0) == "0f（0.00秒）", "0秒")


func _wait_tag() -> void:
	var by_frame := Message.reveal_text("あ<w30f>い", 10.0)
	check(by_frame.text == "あい" and is_equal_approx(float(by_frame.duration), 0.2 + 0.5), "<w30f> は0.5秒の間")
	var by_second := Message.reveal_text("あ<w0.5>い", 10.0)
	check(is_equal_approx(float(by_frame.duration), float(by_second.duration)), "<w30f> と <w0.5> は同じ長さ")
	check(Message.reveal_text("<w1.5f>", 10.0).text == "<w1.5f>", "小数のフレームは文字のまま")
	check(Message.reveal_text("<w-3f>", 10.0).text == "<w-3f>", "負のフレームは文字のまま")
	check(Message.reveal_text("<wf>", 10.0).text == "<wf>", "数のない <wf> は文字のまま")
	var paused := Message.reveal_text("あ<w30f><p>", 10.0)
	check(is_equal_approx(float(paused.stops[0].time), 0.6), "<w30f> は <p> の時刻に足される")
