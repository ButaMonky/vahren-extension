# 物に付けられる効果を1つずつ、既定の値と数値・選択肢を1つずつ変えた値で描き、絵が変わるかを調べる。
# 既定でも何も変わらない効果と、動かしても絵が変わらない項目を一覧にする（効いていない所の洗い出し用）。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Fields := preload("res://scripts/strategy/cutscene_filter_fields.gd")
const Options := preload("res://scripts/strategy/cutscene_filter_options.gd")

# 音・シーンチェンジ・カメラ・座標の帯など、物に付けた絵の効果として見られないもの。
const SKIP := ["音量フェード", "モノラル化", "音量調整", "スクリプト制御", "カメラ制御オプション", "座標", "拡大率", "透明度", "回転",
	"目標中心回転", "目標サイズ固定視野角", "手ぶれ", "平行光源(カメラ制御)", "スポット光源(カメラ制御)", "点光源(カメラ制御)",
	"環境光(カメラ制御)", "ライトブルーム(カメラ制御)", "材質設定(カメラ制御)", "オフスクリーン描画"]
const TIMES := [0.15, 0.5, 1.2, 1.9]
# 既定のままでは働かない効果に、働く条件だけを先に入れる（基準の色は絵の赤の部分）。
const PRESETS := {
	"特定色域変換": {"変換前の色": "d94033"},
	"クロマキー": {"基準色": "d94033"},
	"カラーキー": {"基準色": "d94033"},
}

var folder := ""
var canvas: Control
var dead := []
var picture := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	folder = "user://effect-sweep-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	# 4色の四分円と、真ん中に透明な穴、右下に細かい縞のある 120×120 の絵。
	var image := Image.create_empty(120, 120, false, Image.FORMAT_RGBA8)
	for y in 120:
		for x in 120:
			var c := Color(0.85, 0.25, 0.2) if x < 60 and y < 60 else Color(0.2, 0.75, 0.3) if y < 60 \
				else Color(0.2, 0.3, 0.85) if x < 60 else Color(0.9, 0.9, 0.85)
			# 左下は色相が横に一周する帯。
			if x < 60 and y >= 60:
				c = Color.from_hsv(float(x) / 60.0, 0.4 + float(y - 60) / 100.0, 0.9)
			if x >= 60 and y >= 60 and (x / 4) % 2 == 0:
				c = Color(0.1, 0.1, 0.1)
			if Vector2(x - 60, y - 60).length() < 12.0:
				c = Color(0, 0, 0, 0)
			image.set_pixel(x, y, c)
	image.save_png(folder.path_join("base.png"))
	picture = folder.path_join("base.png")
	var which: String = OS.get_environment("SWEEP_CANVAS")
	canvas = (PreviewCanvas if which == "preview" else Canvas).new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var only: String = OS.get_environment("SWEEP_ONLY")
	var plain := await _render([])
	for title: String in Fields.ROWS:
		if title in SKIP or title.ends_with("(シーンチェンジ)") or title == "シーンチェンジ":
			continue
		if not only.is_empty() and not title in only.split(","):
			continue
		var base_item := _effect(title, {}, {})
		var base := await _render([base_item])
		var notes := []
		if _same(base, plain):
			notes.append("既定で変化なし")
		for key: String in Fields.ROWS[title]:
			if Fields.NUMBERS.has(key):
				var row: Array = Fields.NUMBERS[key]
				var low: float = row[1]
				var high: float = row[2]
				var start: float = base_item.properties.get(key, row[4])
				var span := minf(high - low, 400.0)
				# 絵の大きさ（120）の倍数にならないよう少しずらす。
				var moved := start + span * 0.3 + 7.0 if start + span * 0.3 + 7.0 <= high else start - span * 0.3 - 7.0
				moved = clampf(moved, low, high)
				var got := await _render([_effect(title, {key: moved}, {})])
				if _same(got, base):
					notes.append("%s(%s→%s)" % [row[0], start, moved])
			else:
				var now: Variant = base_item.filter_options.get(key)
				var tries := []
				if now is bool:
					tries = [not now]
				else:
					var list: Array = Options.CHOICES.get(title + "/" + key, [])
					if key == "色補間":
						list = Options.CHOICES["グラデーション/色補間"]
					for value: Variant in list:
						if value != now:
							tries.append(value)
				var changed := tries.is_empty()
				for value: Variant in tries:
					var got := await _render([_effect(title, {}, {key: value})])
					if not _same(got, base):
						changed = true
					elif not (now is bool):
						notes.append("%s=%s" % [key, value])
				if now is bool and not changed:
					notes.append("%s(切替)" % key)
		if not notes.is_empty():
			dead.append("%s: %s" % [title, ", ".join(notes)])
			print("△ %s: %s" % [title, ", ".join(notes)])
	print("--- 変化しない所 %d 件 ---" % dead.size())
	quit(0)


func _effect(title: String, properties: Dictionary, options: Dictionary) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	item.filter_options.merge(PRESETS.get(title, {}), true)
	if title == "画像合成":
		item.filter_options["画像"] = picture
	item.filter_options.merge(options, true)
	return item


func _render(effects: Array) -> Array:
	var track := {"id": "picture", "kind": "portrait", "start": 0.0, "end": 2.0,
		"source": folder.path_join("base.png"), "properties": {"x": 640.0, "y": 420.0, "scale": 1.0}}
	if not effects.is_empty():
		track.attached_effects = effects
	var shot := {"duration": 2.0, "tracks": [track]}
	canvas.present(shot)
	var images := []
	for time: float in TIMES:
		canvas.seek(time)
		for i in 3:
			await process_frame
			await RenderingServer.frame_post_draw
		images.append(root.get_texture().get_image())
	return images


func _same(a: Array, b: Array) -> bool:
	for i in a.size():
		if not _same_image(a[i], b[i]):
			return false
	return true


func _same_image(a: Image, b: Image) -> bool:
	if a.get_size() != b.get_size():
		return false
	var da := a.get_data()
	var db := b.get_data()
	var differ := 0
	for i in range(0, da.size(), 4 * 7):
		if absi(int(da[i]) - int(db[i])) + absi(int(da[i + 1]) - int(db[i + 1])) + absi(int(da[i + 2]) - int(db[i + 2])) > 6:
			differ += 1
			if differ > 3:
				return false
	return true
