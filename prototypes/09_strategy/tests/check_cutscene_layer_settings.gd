# レイヤー設定（X・Y・音量・左右）とシーンの設定（解像度・背景色・フレームレート）の値が、再生の計算に効くかを確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Layers := preload("res://scripts/strategy/cutscene_layers.gd")
const SceneValues := preload("res://scripts/strategy/cutscene_scene_values.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Units := preload("res://scripts/strategy/cutscene_time_units.gd")

var good := 0
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_layer_values()
	_layer_sampling()
	_scene_values()
	print("check_cutscene_layer_settings: 成功 %d、失敗 %d" % [good, bad])
	quit(int(bad > 0))


# 作品への書き方・段の移動・確かめ。
func _layer_values() -> void:
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": []}
	Layers.set_setting(shot, 3, "x", 120.0)
	Layers.set_setting(shot, 3, "volume", 50.0)
	_check(shot.layer_settings == {"3": {"x": 120.0, "y": 0.0, "volume": 50.0, "pan": 0.0}}, "既定と違う段だけを書く")
	_check(Layers.settings(shot, 1) == Layers.SETTING_DEFAULTS, "書いていない段は既定値")
	Layers.set_setting(shot, 3, "pan", 250.0)
	_check(float(shot.layer_settings["3"].pan) == 100.0, "左右は -100〜100 に収める")
	_check(Layers.problem(shot).is_empty(), "書いた値は確かめを通る")
	_check(Layers.last_named(shot) == 3, "設定のある空き段も表示の行に数える")
	Layers.shift_from(shot, 2, 1)
	_check(shot.layer_settings.has("4") and not shot.layer_settings.has("3"), "段の挿入で設定が付いていく")
	Layers.swap(shot, 4, 1)
	_check(shot.layer_settings.has("1") and not shot.layer_settings.has("4"), "段の入れ替えで設定が付いていく")
	for field: String in ["x", "volume", "pan"]:
		Layers.set_setting(shot, 1, field, float(Layers.SETTING_DEFAULTS[field]))
	_check(not shot.has("layer_settings"), "全部既定に戻すと作品から消える")
	for bad_value: Variant in [{"1": {"volume": -1.0}}, {"1": {"pan": 101.0}}, {"1": {"x": "5"}}, {"1": {"zoom": 1.0}},
			{"0": {"x": 1.0}}, {"1": 3}, []]:
		var broken := {"duration": 1.0, "tracks": [], "layer_settings": bad_value}
		_check(not Layers.problem(broken).is_empty(), "不正なレイヤー設定を断る %s" % str(bad_value))


# 段の物の位置と音に掛かる。ほかの段と、効果だけの物には掛からない。
func _layer_sampling() -> void:
	var portrait := {"id": "p", "kind": "portrait", "layer": 2, "start": 0.0, "end": 4.0, "source": "a.png", "properties": {}}
	var other := {"id": "q", "kind": "portrait", "layer": 3, "start": 0.0, "end": 4.0, "source": "b.png", "properties": {}}
	var back := {"id": "b", "kind": "background", "layer": 1, "start": 0.0, "end": 4.0, "source": "c.png", "properties": {}}
	var text := {"id": "t", "kind": "text", "layer": 2, "start": 0.0, "end": 4.0, "properties": {"text": "あ"}}
	var sound := {"id": "s", "kind": "audio", "layer": 2, "start": 0.0, "end": 4.0, "source": "s.wav",
		"properties": {"volume": 0.8, "pan": -20.0}}
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": [back, portrait, text, sound, other],
		"layer_settings": {"1": {"x": -30.0, "y": 10.0}, "2": {"x": 100.0, "y": -50.0, "volume": 50.0, "pan": 50.0}}}
	var plain := shot.duplicate(true)
	plain.erase("layer_settings")
	var moved := Cuts.sample(shot, 1.0)
	var base := Cuts.sample(plain, 1.0)
	var p: Dictionary = moved.portraits.filter(func(f: Dictionary) -> bool: return f.id == "p")[0].pose
	var p0: Dictionary = base.portraits.filter(func(f: Dictionary) -> bool: return f.id == "p")[0].pose
	_check(is_equal_approx(float(p.x), float(p0.x) + 100.0) and is_equal_approx(float(p.y), float(p0.y) - 50.0), "立ち絵が段の X・Y だけ動く")
	var q: Dictionary = moved.portraits.filter(func(f: Dictionary) -> bool: return f.id == "q")[0].pose
	var q0: Dictionary = base.portraits.filter(func(f: Dictionary) -> bool: return f.id == "q")[0].pose
	_check(float(q.x) == float(q0.x) and float(q.y) == float(q0.y), "設定の無い段は動かない")
	var b: Dictionary = moved.backgrounds[0].pose
	var b0: Dictionary = base.backgrounds[0].pose
	_check(is_equal_approx(float(b.x), float(b0.x) - 30.0) and is_equal_approx(float(b.y), float(b0.y) + 10.0), "背景も段の X・Y だけ動く")
	var t: Dictionary = moved.texts[0]
	var shift: Transform2D = t.get("group_transform", Transform2D.IDENTITY)
	_check(shift.origin.is_equal_approx(Vector2(100.0, -50.0)), "テキストは描くときの行列で動く")
	var a: Dictionary = moved.audio[0].pose
	_check(is_equal_approx(float(a.volume), 0.4) and is_equal_approx(float(a.pan), 30.0), "音量は掛け算、左右は足し算")
	shot.layer_settings["2"].pan = 100.0
	_check(is_equal_approx(float(Cuts.sample(shot, 1.0).audio[0].pose.pan), 80.0), "左右を足した値")
	sound.properties.pan = 60.0
	_check(is_equal_approx(float(Cuts.sample(shot, 1.0).audio[0].pose.pan), 100.0), "左右は右端で止まる")
	var checked := {"duration": 4.0, "layer_order": "free", "tracks": [sound], "layer_settings": shot.layer_settings}
	_check(Cuts.validate(checked).is_empty(), "レイヤー設定のある作品を確かめに通せる")


# シーンの設定の読み方と、時間の単位・スクリプトの obj の値。
func _scene_values() -> void:
	var shot := {"duration": 2.0, "tracks": [], "scene_settings": {"width": "1280", "height": "720", "rate": "30", "background": "#336699"}}
	_check(SceneValues.size(shot) == Vector2(1280, 720), "解像度を入力欄の文字から読む")
	_check(SceneValues.rect(shot) == Rect2(320, 180, 1280, 720), "枠の中心は舞台の中心")
	_check(SceneValues.rate(shot) == 30.0 and SceneValues.rate({}) == 60.0, "フレームレート（未設定は 60）")
	_check(SceneValues.background(shot) == Color("#336699") and SceneValues.background({}).a == 0.0, "背景色（空欄は透明）")
	shot.scene_settings.width = "abc"
	_check(SceneValues.size(shot) == Vector2(1920, 1080), "読めない解像度は 1920×1080")
	shot.scene_settings.width = 1280
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 1.0, 2.0, 1, {"shot": shot, "start": 1.0})
	_check(int(values.frame) == 30 and int(values.totalframe) == 60 and float(values.framerate) == 30.0, "obj.frame はシーンのフレームレートで数える")
	_check(float(values.screen_w) == 1280.0 and float(values.screen_h) == 720.0, "obj.screen_w・screen_h はシーンの解像度")
	var old := ScriptControl.values_of({}, 1.0, 2.0, 1)
	_check(int(old.frame) == 60 and float(old.framerate) == 60.0, "作品が無いときは今までどおり 60")
	_check(Units.to_frames(1.5, 30.0) == 45 and is_equal_approx(Units.from_frames(45, 30.0), 1.5), "時間の単位をフレームレートで換算")
	_check(Units.parse_position("1:29", 0, 30.0).seconds > 1.9 and Units.parse_position("1:30", 0, 30.0).seconds < 0.0, "秒:コマのコマは 0〜29")
	_check(is_equal_approx(Units.parse_position("1:30", 0).seconds, 1.5), "省くと今までどおり 60")


func _check(ok: bool, label: String) -> bool:
	if ok:
		good += 1
	else:
		bad += 1
		printerr("NG ", label)
	return ok
