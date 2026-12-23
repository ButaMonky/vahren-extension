# スクリプト制御の sound（#2673 段階7e）：文が呼んだ効果音を集めて、名前からファイルを探す。画面の部品は持たない。
# 鳴らすのは描画面（cutscene_canvas.gd）。use で何も入れていなければ集めないので、書き出し・小さい絵・診断は無音になる。
# Lua の結果と同じく辞書の鍵は文字（String）で書く。
extends RefCounted

const Assets := preload("cutscene_script_assets.gd")
const Bundled := preload("bundled_path.gd")
const Rig := preload("res://scripts/motion_rig.gd")

# cutscene_canvas.gd の SOURCE_BASE と同じ（音の帯の素材の場所の基準。描画面を読み込むと循環するのでここにも書く）。
const SOURCE_BASE := "res://data/strategy/scenario.json"
const EXTENSIONS := ["wav", "ogg", "mp3"]
const BUNDLED := {"thunder": "res://assets/sounds/thunder.wav", "rumble": "res://assets/sounds/rumble.wav",
	"rain_loop": "res://assets/sounds/rain_loop.wav", "water_rush": "res://assets/sounds/water_rush.wav"}

static var _sink: Variant = null
static var _document := {}
static var _outer := {}
static var _scope := ""


# sink は Array。null なら集めない。document＝採時中の場面、outer＝描画面の場面、scope＝入れ子の場面の道順。
static func use(sink: Variant, document := {}, outer := {}, scope := "") -> void:
	_sink = sink
	_document = document
	_outer = outer
	_scope = scope


# 過去の時刻の採時（残像など）の間、集めるのを止める。返した値を restore に渡して戻す。
static func hold() -> Variant:
	var held: Variant = _sink
	_sink = null
	return held


static func restore(sink: Variant) -> void:
	_sink = sink


# 問題なく終わった文の呼び出しを積む。object_id は物（帯）の id。
static func collect(requests: Array, object_id: String) -> void:
	if not _sink is Array or requests.is_empty():
		return
	var group := _group_of(object_id)
	for request: Variant in requests:
		if not request is Dictionary:
			continue
		var name := str(request.get("name", ""))
		_sink.append({"op": str(request.get("op", "")), "key": "%s|%s|%s" % [_scope, group, name], "name": name,
			"volume": float(request.get("volume", 100.0)), "pan": float(request.get("pan", 0.0)),
			"speed": float(request.get("speed", 100.0)), "shot": _document, "outer": _outer})


# 分割した帯は同じ物として扱う（split_group か id）。
static func _group_of(object_id: String) -> String:
	for scene: Dictionary in [_document, _outer]:
		for track: Variant in scene.get("tracks", []):
			if track is Dictionary and str(track.get("id", "")) == object_id:
				return str(track.get("split_group", object_id))
	return object_id


# 名前 → ファイルの場所（仕様 3.1 の順）。無ければ ""。
static func resolve(name: String, shot: Dictionary, outer := {}) -> String:
	if name.is_empty():
		return ""
	var band := _band(name, shot)
	if band.is_empty():
		band = _band(name, outer)
	if not band.is_empty():
		return band
	var file := _file(name)
	if not file.is_empty():
		return file
	return str(BUNDLED.get(name, ""))


# 音の帯の名前（トラック名。name、無ければ title、無ければ id）が同じ最初の帯の素材。無効の帯も使える。
static func _band(name: String, scene: Dictionary) -> String:
	var source_scene: Variant = scene.get("sound_scene", scene)
	if not source_scene is Dictionary:
		return ""
	for track: Variant in source_scene.get("tracks", []):
		if not track is Dictionary or str(track.get("kind", "")) != "audio" or track.has("clear_audio_buffer"):
			continue
		if str(track.get("name", track.get("title", track.get("id", "")))) != name:
			continue
		var source := str(track.get("source", ""))
		if not source.is_empty():
			return Rig.image_path(SOURCE_BASE, source)
	return ""


# 作品のフォルダ（無ければ同梱）の sounds/ の中のファイル。外へ出る書き方は断る。
static func _file(name: String) -> String:
	var text := name.replace("\\", "/")
	if text.is_absolute_path() or text.contains(":") or ".." in text.split("/"):
		return ""
	var found := Assets.resolve("sounds/" + text, EXTENSIONS)
	if found.is_empty():
		return ""
	var ignore_case := OS.get_name() == "Windows" or OS.get_name() == "macOS"
	for base: String in [Assets.root, ProjectSettings.globalize_path(Assets.root), Assets.BUNDLED_ROOT]:
		if Bundled.is_inside(found, base.path_join("sounds"), ignore_case):
			return found if FileAccess.file_exists(found) or ResourceLoader.exists(found) else ""
	return ""
