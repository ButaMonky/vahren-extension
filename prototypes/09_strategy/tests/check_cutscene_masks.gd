# 演出マスクの既定値、キーの時間、画面外の範囲、PNGの保存互換を確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _passed := 0
var _failed := 0


# 実際の台本と同じ形式で、立ち絵と子の演出にマスクを付ける。
func _initialize() -> void:
	var old := _portrait()
	var original := Cuts.sample(_shot(old), 0.5)
	if _check(original.portraits[0].get("mask") == {}, "古い立ち絵は空のマスクのまま"):
		_shapes()
		_png()
		_invalid()
	print("演出マスクの計算　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 親の帯の時刻でマスクの値を決める。子の読み始める時刻は別に保つ。
func _shapes() -> void:
	var api: Variant = Cuts
	var track := _portrait()
	track.mask = {}
	var frame: Dictionary = Cuts.sample(_shot(track), 1.0).portraits[0]
	_check(Cuts.validate(_shot(track)).is_empty() and frame.mask.kind == "rectangle"
		and frame.mask.x == 480.0 and frame.mask.y == 270.0 and frame.mask.width == 960.0
		and frame.mask.height == 540.0 and frame.mask.feather == 0.0 and not frame.mask.invert,
		"項目を省略すると中央の四角いマスクになる")
	var visible: Dictionary = api.channels_for(track)
	_check(visible.opacity == 1.0 and visible.mask_width == 960.0 and visible.mask_feather == 0.0,
		"立ち絵の元の項目とマスクの基準値を一緒に提示する")
	visible.mask_width = 5.0
	_check(api.channels_for(track).mask_width == 960.0 and track.mask.is_empty(),
		"項目の一覧を使っても保存した基準値を書き換えない")
	track.mask = {"kind":"ellipse", "invert":true, "x":40.0, "feather":8.0}
	track.keys = {"mask_x":[[0.0, 100.0, "in"], [2.0, 500.0]],
		"mask_width":[[0.0, 100.0], [2.0, 300.0]],
		"mask_feather":[[0.0, 10.0, "step"], [1.0, 70.0]]}
	var shot := _shot(track)
	var sampled: Dictionary = Cuts.sample(shot, 1.5).portraits[0]
	_check(Cuts.validate(shot).is_empty() and sampled.mask.kind == "ellipse" and sampled.mask.invert
		and is_equal_approx(float(sampled.mask.x), 150.0) and is_equal_approx(float(sampled.mask.width), 200.0),
		"開始からの時間で楕円の位置と幅の曲線を評価する")
	_check(sampled.mask.feather == 70.0 and Cuts.sample(shot, 1.0).portraits[0].mask.feather == 10.0,
		"境界のぼかしにも瞬時切り替えのキーを使う")
	_check(not sampled.pose.has("mask_x") and not sampled.pose.has("mask_width") and not sampled.pose.has("mask_feather"),
		"マスクのキーを立ち絵の位置や姿勢へ混ぜない")
	Cuts.sample(shot, 2.4)
	_check(Cuts.sample(shot, 1.5).portraits[0].mask == sampled.mask, "巻き戻すと同じマスクが返る")
	track.mask.enabled = false
	_check(api.channels_for(track).has("mask_width") and Cuts.sample(shot, 1.5).portraits[0].mask.is_empty(),
		"無効にすると描画だけを外し、設定とキーは残す")
	var nested := {"id":"child", "kind":"composition", "start":1.0, "end":4.0, "source_in":0.75,
		"shot":{"duration":3.0, "tracks":[]}, "mask":{"kind":"rectangle", "y":100.0},
		"keys":{"mask_y":[[0.0, 120.0], [2.0, 420.0]]}}
	var grouped := _shot(nested)
	var child: Dictionary = Cuts.sample(grouped, 2.0).compositions[0]
	_check(Cuts.validate(grouped).is_empty() and child.time == 1.75 and child.mask.y == 270.0,
		"子の読み始め位置は再生時刻にだけ効き、マスクは親の帯で動く")


# 画像自体の透過を使い、四角や楕円で使ったぼかしの設定を壊さない。
func _png() -> void:
	var api: Variant = Cuts
	var track := _portrait()
	track.mask = {"kind":"png_alpha", "source":"shape.PNG", "feather":100.0}
	track.keys = {"mask_feather":[[0.0, 20.0], [1.0, 120.0]], "mask_x":[[0.0, -1920.0], [1.0, 3840.0]]}
	var shot := _shot(track)
	var copy: Dictionary = JSON.parse_string(JSON.stringify(shot))
	var keyed: Dictionary = Cuts.sample(copy, 1.0).portraits[0].mask
	_check(Cuts.validate(copy).is_empty() and keyed.kind == "png_alpha" and keyed.source == "shape.PNG"
		and keyed.feather == 0.0 and is_equal_approx(float(keyed.x), 960.0),
		"PNGの透明度を使う帯は、保存し直しても位置だけを時刻で変える")
	var saved: Dictionary = copy.tracks[0]
	_check(not api.channels_for(saved).has("mask_feather") and saved.keys.has("mask_feather")
		and saved.mask.feather == 100.0, "PNGへ切り替えても元のぼかし設定を失わない")
	saved.mask.kind = "ellipse"
	_check(api.channels_for(saved).has("mask_feather") and Cuts.sample(copy, 1.0).portraits[0].mask.feather == 70.0,
		"形に戻したとき保存したぼかしキーが使える")


# 設定として保存すべき値、対象外の帯、数値の限界を区別する。
func _invalid() -> void:
	var track := _portrait()
	for invalid: Variant in [null, "rectangle", {"kind":"triangle"}, {"enabled":0}, {"invert":null},
			{"kind":"png_alpha"}, {"kind":"png_alpha", "source":"asset.svg"}, {"source":8},
			{"x":-1920.01}, {"y":2160.01}, {"width":0}, {"height":2161}, {"feather":513}, {"x":INF}, {"height":NAN}]:
		track.mask = invalid
		_check(not Cuts.validate(_shot(track)).is_empty(), "不正なマスクの形・素材・値を拒む")
	track.mask = {"x":-1920.0, "y":2160.0, "width":3840.0, "height":2160.0, "feather":512.0}
	_check(Cuts.validate(_shot(track)).is_empty(), "画面外の指定も定めた境界なら使える")
	track.properties = {"mask_x":5.0}
	_check(not Cuts.validate(_shot(track)).is_empty(), "マスクの基準値を立ち絵の設定欄に保存しない")
	track.properties.clear()
	track.keys = {"mask_height":[[0.0, 2160.01]]}
	_check(not Cuts.validate(_shot(track)).is_empty(), "高さの範囲外のキーを拒む")
	track.keys = {"mask_x":[[0.0, 30.0]]}
	track.erase("mask")
	_check(not Cuts.validate(_shot(track)).is_empty(), "マスクを持たない帯のキーは受け付けない")
	track.keys.clear()
	track.mask = {}
	track.kind = "audio"
	_check(not Cuts.validate(_shot(track)).is_empty(), "音の帯にはマスクを付けない")


# 対象の立ち絵だけを含む台本を作る。
func _shot(track: Dictionary) -> Dictionary:
	return {"duration":4.0, "tracks":[track]}


# キーの計算開始を確認できるよう半秒の余白を空ける。
func _portrait() -> Dictionary:
	return {"id":"portrait", "kind":"portrait", "start":0.5, "end":4.0}


# 失敗した項目だけをログへ出す。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok
