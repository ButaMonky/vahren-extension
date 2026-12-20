# 原作式の技の再生の絵（#1497 段階7）。classic_skill_playback.gd の記録を、上から見た小さな戦場に描く。
# 撃ち手は青、的は赤、弾は部品ごとの色の四角（幅・高さは原作の px を 32px＝1マスで縮める）。
# 部品に絵（image）があれば、戦闘画面と同じ決まり（classic_shot_looks.gd）で絵を描く（#1689）：コマ送り・色・回転・
# 根元と先の透明度・高さ（上へずらし、地面に影）・不透明度。bright は加算、消えた所の光と画面の揺れも出す。
extends Control

const Looks := preload("res://scripts/classic_shot_looks.gd")

const TICK_RATE := 30.0
const COLORS := [Color(1.0, 0.85, 0.3), Color(0.4, 0.9, 1.0), Color(1.0, 0.5, 0.8), Color(0.6, 1.0, 0.5),
	Color(1.0, 0.6, 0.3), Color(0.8, 0.7, 1.0)]

# 押されたときに記録を作る関数（RefCounted の classic_skill_playback を返す）。
var rebuild: Callable
var frame := 0
var playing := false
# ゆっくり再生（4分の1の速さ）。原作式の弾は速いので、動きを目で追うときに使う。
var slow := false
var play_button: Button
var seek: HSlider
var info: Label
var _playback: RefCounted
var preview_caster_chip_path := ""
var _clock := 0.0
var _texture_add: Control
var _bright: Control   # 加算で描く子（bright の弾と光）


func _ready() -> void:
	clip_contents = true
	set_process(false)
	_bright = BrightPass.new()
	_bright.name = "ClassicBright"
	_bright.view = self
	_bright.material = Looks.additive_material()
	_bright.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bright.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bright)
	_texture_add = BrightPass.new()
	_texture_add.name = "ClassicTextureAdd"
	_texture_add.view = self
	_texture_add.texture_add = true
	_texture_add.material = Looks.Blend.material()
	_texture_add.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texture_add.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_texture_add)


# 加算で描く子。中身は持ち主（この再生の絵）が描く。
class BrightPass extends Control:
	var view
	var texture_add := false

	func _draw() -> void:
		if view != null:
			view.draw_shots(self, not texture_add, false, texture_add)


# 再生のボタン・刻みの位置・説明を parent に足す。
func add_controls(parent: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	play_button = Button.new()
	play_button.name = "ClassicPlay"
	play_button.text = "再生"
	play_button.pressed.connect(toggle)
	row.add_child(play_button)
	seek = HSlider.new()
	seek.name = "ClassicSeek"
	seek.min_value = 0
	seek.max_value = 1
	seek.step = 1
	seek.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seek.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seek.value_changed.connect(func(value: float):
		if ensure():
			show_frame(int(value)))
	row.add_child(seek)
	var slow_box := CheckBox.new()
	slow_box.name = "ClassicSlow"
	slow_box.text = "ゆっくり"
	slow_box.tooltip_text = "4分の1の速さで再生します"
	slow_box.toggled.connect(func(on: bool): slow = on)
	row.add_child(slow_box)
	info = Label.new()
	info.name = "ClassicPlaybackInfo"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = custom_minimum_size.x
	info.text = "「再生」を押すと、技を1回使ったときの弾の動きを見られます。"
	parent.add_child(info)


# 技を直したら記録を捨てる（次に再生するときに作り直す）。
func mark_stale() -> void:
	_playback = null
	playing = false
	set_process(false)
	if play_button != null:
		play_button.text = "再生"
	queue_redraw()
	if _bright != null:
		_bright.queue_redraw()
	if _texture_add != null:
		_texture_add.queue_redraw()


# 記録が無ければ作る。再生できないときは説明を出して false。
func ensure() -> bool:
	if _playback == null and rebuild.is_valid():
		_playback = rebuild.call()
		if seek != null:
			seek.set_value_no_signal(0)
			seek.max_value = maxi(1, _playback.frames.size() - 1) if _playback.problem.is_empty() else 1
	if _playback == null:
		return false
	if not _playback.problem.is_empty():
		if info != null:
			info.text = _playback.problem
		return false
	return true


func toggle() -> void:
	if playing:
		playing = false
		set_process(false)
		play_button.text = "再生"
		return
	if not ensure():
		return
	if frame >= _playback.frames.size() - 1:
		frame = 0
	playing = true
	_clock = 0.0
	set_process(true)
	play_button.text = "止める"
	show_frame(frame)


func _process(delta: float) -> void:
	_clock += delta * (0.25 if slow else 1.0)
	var steps := floori(_clock * TICK_RATE)
	if steps <= 0:
		return
	_clock -= steps / TICK_RATE
	var next := frame + steps
	if next >= _playback.frames.size() - 1:
		next = _playback.frames.size() - 1
		playing = false
		set_process(false)
		play_button.text = "再生"
	show_frame(next)


func show_frame(index: int) -> void:
	if _playback == null or _playback.frames.is_empty():
		return
	frame = clampi(index, 0, _playback.frames.size() - 1)
	if seek != null:
		seek.set_value_no_signal(frame)
	if info != null:
		var shots: PackedFloat32Array = _playback.frames[frame]
		info.text = "%.2f 秒　見えている弾 %d　当たり %d 回（ここまで）" % [
			(frame + 1) / TICK_RATE, shots.size() / 8, _playback.hits[frame]]
	queue_redraw()
	if _bright != null:
		_bright.queue_redraw()
	if _texture_add != null:
		_texture_add.queue_redraw()


func set_preview_caster_chip(path: String) -> void:
	preview_caster_chip_path = path
	queue_redraw()
	if _bright != null:
		_bright.queue_redraw()
	if _texture_add != null:
		_texture_add.queue_redraw()

func current() -> RefCounted:
	return _playback


# 盤の大きさと置き場所（揺れの分も入れる）。[1マスの px, 左上]。
func board_layout() -> Array:
	var board: Vector2 = Vector2(_playback.board)
	var scale_px := minf(size.x / board.x, size.y / board.y)
	var offset := (size - board * scale_px) * 0.5
	var amount: float = _playback.shake_at(frame) if _playback.has_method(&"shake_at") else 0.0
	if amount > 0.05:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(frame)   # 同じ刻みなら同じ揺れ（刻みの位置を動かしても絵が変わらない）
		offset += Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * amount * scale_px / Looks.PX_PER_TILE
	return [scale_px, offset]


func _ready_to_draw() -> bool:
	return _playback != null and _playback.problem.is_empty() and _playback.board != Vector2i.ZERO


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.14, 0.12))
	if not _ready_to_draw():
		return
	var layout := board_layout()
	var scale_px: float = layout[0]
	var offset: Vector2 = layout[1]
	var board: Vector2 = Vector2(_playback.board)
	draw_rect(Rect2(offset, board * scale_px), Color(0.2, 0.26, 0.2))
	if not _playback.frames.is_empty():
		draw_shots(self, false, true)   # ground の弾と影は撃ち手・的の下
	draw_circle(offset + _playback.caster * scale_px, maxf(3.0, 0.3 * scale_px), Color(0.4, 0.6, 1.0))
	draw_circle(offset + _playback.target * scale_px, maxf(3.0, 0.3 * scale_px), Color(1.0, 0.35, 0.3))
	if not _playback.frames.is_empty():
		draw_shots(self, false, false)


# 弾を描く。bright は加算の子から呼ぶ。ground は撃ち手・的の下に描く弾（と浮いた弾の影）。
func draw_shots(canvas: CanvasItem, bright: bool, ground := false, texture_add := false) -> void:
	if not _ready_to_draw() or _playback.frames.is_empty():
		return
	var layout := board_layout()
	var scale_px: float = layout[0]
	var offset: Vector2 = layout[1]
	var px := scale_px / Looks.PX_PER_TILE   # 原作の 1px が画面で何 px か
	var shots: PackedFloat32Array = _playback.frames[frame]
	var looks: PackedFloat32Array = _playback.looks[frame] if frame < _playback.looks.size() else PackedFloat32Array()
	var ages: PackedFloat32Array = _playback.ages[frame] if frame < _playback.ages.size() else PackedFloat32Array()
	var headings: PackedVector2Array = _playback.headings[frame] if frame < _playback.headings.size() else PackedVector2Array()
	var font := get_theme_default_font()
	for i in shots.size() / Looks.SHOT_STRIDE:
		var k := i * Looks.SHOT_STRIDE
		var part := int(shots[k])
		var look: Dictionary = _playback.style_of(part)
		var has_look := looks.size() >= (i + 1) * Looks.LOOK_STRIDE
		var z := looks[i * 4] if has_look else 0.0
		var alpha := clampf(looks[i * 4 + 1] / 255.0, 0.0, 1.0) if has_look else 1.0
		var movetype := int(looks[i * 4 + 2]) if has_look else 0
		var drop_degree := looks[i * 4 + 3] if has_look else 0.0
		var foot: Vector2 = offset + Vector2(shots[k + 1], shots[k + 2]) * scale_px
		var center := foot + Looks.lift(z, movetype, drop_degree) * px
		var tex := Looks.texture(preview_caster_chip_path if look.caster_image else look.image)
		if ground and not bright and z > 4.0 and not look.ground:
			canvas.draw_circle(foot, maxf(2.0, maxf(shots[k + 5], shots[k + 6]) * 0.35 * px), Color(0, 0, 0, 0.3 * alpha))
		var half := Vector2(maxf(2.0, shots[k + 5] * px), maxf(2.0, shots[k + 6] * px)) * 0.5
		var color: Color = COLORS[part % COLORS.size()]
		if not bright and not ground and not texture_add and font != null and k < 8 * 6:
			canvas.draw_string(font, center + Vector2(half.x + 2, -half.y), _playback.part_label(part),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)
		if look.get("skip_numbered_body", false):
			continue
		if (tex != null and bool(look.texture_add)) != texture_add:
			continue
		var wants_ground: bool = look.ground_layer
		if wants_ground != ground or (tex != null and bool(look.bright) != bright) or (tex == null and bright):
			continue
		var dir := Vector2(shots[k + 3], shots[k + 4])
		if look.wave_face and i < headings.size():
			dir = headings[i]
		if movetype == Looks.MOVETYPE_DROP and z > 0.0:
			dir = Looks.fall_heading(drop_degree)
		elif Looks.thrown(movetype) and dir.length_squared() > 0.0001:
			dir = Looks.throw_heading(dir.normalized(), drop_degree)   # 投げる弾は弧に沿って向きを変える
		var age := ages[i] if i < ages.size() else 0.0
		if tex != null:
			if Looks.hide_zero_size_body(look, Vector2(shots[k + 5], shots[k + 6])):
				continue
			var activity := -1
			if bool(look.get("native_anime_clock", false)):
				var timeline: Array = _playback.anime_activity
				if frame < timeline.size() and i < timeline[frame].size():
					activity = int(timeline[frame][i])
			var region := Looks.frame_rect(look, tex.get_size(), age, activity, z if has_look else -1.0)
			Looks.draw_image(canvas, tex, region, center, half * 2.0, Looks.angle(look, dir.normalized(), age),
				Color(look.color, alpha), look)
		else:
			canvas.draw_set_transform(center, dir.angle() if dir.length_squared() > 0.0001 else 0.0)
			canvas.draw_rect(Rect2(-half, half * 2.0), Color(color, 0.45 * alpha))
			canvas.draw_rect(Rect2(-half, half * 2.0), Color(color, alpha), false, 1.0)
			canvas.draw_set_transform(Vector2.ZERO)
	if bright:
		_draw_flashes(canvas, scale_px, offset)
	elif not ground and not texture_add:
		_draw_rays(canvas, scale_px, offset)


# 射線（ray）：再生の撃ち手は人の操作する側なので、色があれば出た所から弾まで線を引く。
func _draw_rays(canvas: CanvasItem, scale_px: float, offset: Vector2) -> void:
	if frame >= _playback.rays.size():
		return
	var rays: PackedFloat32Array = _playback.rays[frame]
	var shots: PackedFloat32Array = _playback.frames[frame]
	for i in mini(rays.size() / Looks.RAY_STRIDE, shots.size() / Looks.SHOT_STRIDE):
		var r := i * Looks.RAY_STRIDE
		if rays[r] < 0.5:
			continue
		var start := offset + Vector2(rays[r + 1], rays[r + 2]) * scale_px
		var end := offset + Vector2(shots[i * 8 + 1], shots[i * 8 + 2]) * scale_px
		var part := int(shots[i * Looks.SHOT_STRIDE])
		var tint := Color8(int(rays[r + 4]), int(rays[r + 5]), int(rays[r + 6]), int(rays[r + 3]))
		Looks.draw_ray(canvas, start, end, tint, 1.0, false, _playback.style_of(part).get("vt_ray_gradient", false))


# 消えた所の光（flash・flash_image）。
func _draw_flashes(canvas: CanvasItem, scale_px: float, offset: Vector2) -> void:
	for flash: Dictionary in _playback.flashes_at(frame):
		var look: Dictionary = _playback.style_of(int(flash.part))
		var point: Vector2 = offset + flash.pos * scale_px
		var tint := Color(look.get("flash_color", look.color), clampf(float(flash.fade), 0.0, 1.0))
		var tex := Looks.texture(look.flash_image)
		var px := scale_px / Looks.PX_PER_TILE
		if tex != null:
			canvas.draw_texture_rect(tex, Rect2(point - tex.get_size() * px * 0.5, tex.get_size() * px), false, tint)
		else:
			var radius := maxf(3.0, maxf(flash.size.x, flash.size.y) * 0.6 * px)
			canvas.draw_circle(point, radius, Color(tint, tint.a * 0.35))
			canvas.draw_circle(point, radius * 0.5, Color(tint, tint.a * 0.7))
