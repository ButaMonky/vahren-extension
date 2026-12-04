# 三つの編集画面が使う時間目盛りを、拡大率や表示範囲を変えて確かめる。
extends SceneTree

const PATH := "res://scripts/editor/timeline_ruler.gd"

var _ok := 0
var _ng := 0


func _initialize() -> void:
	if not ResourceLoader.exists(PATH):
		_check(false, "三画面で共通の秒・コマ目盛り")
	else:
		_run(load(PATH))
	print("時間目盛り　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _run(ruler: Script) -> void:
	var standard := [[1200.0, 0.05], [500.0, 0.1], [180.0, 0.25], [90.0, 0.5],
		[40.0, 1.0], [25.0, 2.0], [10.0, 5.0], [0.1, 500.0]]
	for sample: Array in standard:
		_check(is_equal_approx(ruler.interval(sample[0]), sample[1]), "拡大率 %s で切りのよい秒の間隔を選ぶ" % sample[0])
	var seconds: Array = ruler.marks(0.7, 3.9, 180.0)
	_check(not seconds.is_empty() and seconds[0].at == 0.75 and seconds[-1].at == 3.75,
		"表示左端が半端でも前後の正しい目盛りにそろえる")
	var panned: Array = ruler.marks(0.92, 3.9, 180.0)
	_check(panned == seconds.slice(1), "横に移動しても重なる区間の位置と表示名は同じ")
	_check(panned[0].text == "1秒" and panned[2].text == "1.5秒",
		"秒の文字と必要な小数だけで表示する")
	for rate: float in [24.0, 30.0, 60.0]:
		var zoom := 36.0 * rate
		var frames: Array = ruler.marks(2.0 / rate, 9.0 / rate, zoom, rate)
		_check(frames.size() == 8 and is_equal_approx(frames[1].at, 3.0 / rate)
			and frames[0].text == "2コマ" and frames[1].text.is_empty() and frames[2].text == "4コマ",
			"毎秒%dコマの時計を使い、文字が詰まるところにも目盛りを残す" % rate)
	var wide: Array = ruler.marks(2.0, 6.0, 90.0, 30.0)
	_check(wide[0].text == "2秒", "コマ単位がある時計でも全体では秒を読む")
	var continuous: Array = ruler.marks(0.0, 0.02, 3600.0)
	_check(continuous[-1].text == "0.02秒", "コマが決まっていない演出は拡大しても秒を読む")
	var tiny: Array = ruler.marks(0.0001, 0.0003, 1200000.0)
	_check(tiny.size() == 5 and tiny[0].text == "0.0001秒" and tiny[-1].text == "0.0003秒",
		"短い演出を最大まで拡大しても秒の印を読み分けられる")
	_check(ruler.marks(2.0, 1.0, 120.0).is_empty() and ruler.marks(0.0, 2.0, 0.0).is_empty(),
		"表示幅ゼロや表示範囲の逆転では目盛りを作らない")


func _check(ok: bool, title_text: String) -> void:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG ", title_text)
