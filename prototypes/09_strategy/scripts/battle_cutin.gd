# 原作式の技のカットイン（#1923、docs/codex/tasks/CLASSIC-SKILL.md §2.28）。
#   計算側の知らせ {"type": "cutin", "cutin_type", "picture", "stop", "zoom", "y", ...} を main.gd が受け取り、show_cutin を呼ぶ。
#   技を使った人の一枚絵を、使った人と反対の側に出す（原作 Vahren.exe 0x4210A0）。
#   出方（原作の type）：0＝その場で大きくなりながら濃くなる、1・2＝画面の横から滑り込む、3＝下の隅から出る。
#   出たら wake_time コマ留まり、薄くなって消える（原作 0x423600。留まる長さと消え方の順は仮）。
#   stop のカットインが出ている間は holds_battle() が真になり、main.gd は戦闘の刻みを進めない（原作は出始めに止め、消えるときに戻す）。
#   コマは画面のコマ（1/60 秒、仮）。滑る速さは原作の画面の幅 800 px を基にして、今の画面の幅に合わせる。
#   入力は受け取らない（mouse_filter は IGNORE）。
extends Control

const FRAME_SEC := 1.0 / 60.0    # 原作のカットインの1コマ（仮）
const ORIGINAL_WIDTH := 800.0    # 原作の画面の幅（滑る速さの基準）

var _items: Array = []           # [{rect: TextureRect, from: Rect2, to: Rect2, move, hold, fade, alpha, age, stop}]
var _textures := {}              # 絵のファイル → Texture2D（読めなければ null）


func _init() -> void:
	name = "BattleCutin"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


# stop のカットインが出ている間は真（main.gd が戦闘を止める）。
func holds_battle() -> bool:
	for item in _items:
		if item.stop:
			return true
	return false


# 出ているカットインの数（試験用）。
func showing() -> int:
	return _items.size()


# カットインを出す。caster_left：使った人が画面の左半分にいるか（絵は反対の側に出る）。
# 画面の大きさ screen を渡すと、その大きさで位置を決める（試験用。省略なら今の画面）。
func show_cutin(ev: Dictionary, caster_left: bool, screen := Vector2.ZERO) -> void:
	var texture := _texture(String(ev.get("picture", "")))
	if texture == null and not bool(ev.get("nopic", false)):
		return
	var size := screen if screen != Vector2.ZERO else get_viewport_rect().size
	var zoom := maxf(0.01, float(ev.get("zoom", 1.0)))
	var pic := Vector2(texture.get_size()) * zoom if texture != null else Vector2.ZERO
	var type := int(ev.get("cutin_type", 0))
	var alpha := float(ev.get("alpha", 255)) / 255.0
	var trans := float(ev.get("trans", 8))
	var slide := float(ev.get("slide", 50)) * size.x / ORIGINAL_WIDTH
	# 縦：y があれば絵の真ん中をその割合の高さに、無ければ下に付ける。
	var top := size.y - pic.y
	if ev.has("y"):
		top = float(ev.y) * size.y - pic.y * 0.5
	# 横：使った人と反対の側（原作 0x421C8D）。
	var left := size.x - pic.x if caster_left else 0.0
	var to := Rect2(Vector2(left, top), pic)
	var from := to
	var move := 1
	match type:
		0:   # 真ん中から大きくなる（inflate の分だけ小さい所から）。濃くなる速さで長さが決まる。
			var start := clampf(1.0 - float(ev.get("inflate", 0.0)), 0.0, 1.0)
			from = Rect2(to.get_center() - pic * start * 0.5, pic * start)
			move = maxi(1, roundi(float(ev.get("alpha", 255)) / trans))
		1, 2:   # 画面の端から滑り込む
			from = Rect2(Vector2(-pic.x if not caster_left else size.x, top), pic)
			move = maxi(1, roundi(size.x / slide))
		_:   # 下の隅から
			from = Rect2(Vector2(left, size.y), pic)
			move = maxi(1, roundi(from.position.distance_to(to.position) / slide))
	var rect := TextureRect.new()
	rect.texture = texture
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	var phantoms: Array[TextureRect] = []
	# 明示指定だけ、元絵と別の表示を背面に出す（原作 0x420AA0 / 0x420B40）。
	if texture != null and not bool(ev.get("nopic", false)):
		for i in clampi(int(ev.get("phantom_visible", 0)), 0, 3):
			var ghost := TextureRect.new()
			ghost.texture = texture
			ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ghost.stretch_mode = TextureRect.STRETCH_SCALE
			ghost.hide()
			add_child(ghost)
			phantoms.push_back(ghost)
	add_child(rect)
	_items.append({"rect": rect, "from": from, "to": to, "move": move, "hold": int(ev.get("wake_time", 20)),
		"fade": maxi(1, roundi(float(ev.get("alpha", 255)) / trans)), "alpha": alpha, "age": 0.0,
		"stop": bool(ev.get("stop", false)), "type": type, "phantoms": phantoms,
		"phantom_parent_wake": type == 1 and texture != null and phantoms.size() == 3
			and is_same(ev.get("vt_type1_phantom_parent_wake"), true),
		"fade_then_exit": type == 1 and texture != null and not bool(ev.get("nopic", false))
			and phantoms.is_empty() and is_same(ev.get("vt_type1_hold_then_exit"), true), "trans": trans})
	advance(0.0)


# 画面の時間を進める（_process から毎コマ。試験からも直接呼べる）。戦闘が止まっていても進む。
func advance(delta: float) -> void:
	for i in range(_items.size() - 1, -1, -1):
		var item: Dictionary = _items[i]
		item.age += delta
		var f: float = item.age / FRAME_SEC
		var rect: TextureRect = item.rect
		var a: float = item.alpha
		if item.fade_then_exit and f < item.move + item.hold + item.fade:
			# Keep the EX lifetime while matching original type-1 entry and exit order.
			var depart: float = maxf(0.0, f - float(item.hold + item.fade))
			rect.position = item.to.position.lerp(item.from.position, depart / float(item.move))
			rect.size = item.to.size
			var wake: float = clampf(f / float(maxi(1, item.hold)), 0.0, 1.0) if item.hold > 0 else 1.0
			var opacity: float = maxf(0.0, a * 255.0 * wake - depart * item.trans)
			rect.modulate = Color(1, 1, 1, roundf(opacity) / 255.0)
			continue
		if f < item.move:
			var k: float = f / float(item.move)
			var box: Rect2 = Rect2(item.from.position.lerp(item.to.position, k), item.from.size.lerp(item.to.size, k))
			# Only the imported parent image is anchored; ghosts still use the original entry box.
			rect.position = item.to.position if item.phantom_parent_wake else box.position
			rect.size = box.size
			a *= k if item.type == 0 else 1.0
		else:
			rect.position = item.to.position
			rect.size = item.to.size
			var past: float = f - item.move - item.hold
			if past >= item.fade:
				rect.queue_free()
				for ghost: TextureRect in item.phantoms:
					ghost.queue_free()
				_items.remove_at(i)
				continue
			if past > 0.0:
				a *= 1.0 - past / float(item.fade)
		if item.phantom_parent_wake and item.hold > 0 and f < item.hold:
			a = roundf(a * 255.0 * maxf(f, 0.0) / float(item.hold)) / 255.0
		rect.modulate = Color(1, 1, 1, a)
		_update_phantoms(item, floori(f + 0.000001))


func _update_phantoms(item: Dictionary, frames: int) -> void:
	var hold := maxi(1, int(item.hold))
	var target_alpha := float(item.alpha) * 255.0
	var start_alpha := roundf(target_alpha * 0.25)
	var from: Rect2 = item.from
	var to: Rect2 = item.to
	for i in item.phantoms.size():
		var ghost: TextureRect = item.phantoms[i]
		var age: int = frames - 5 * i
		ghost.visible = frames > 0 and age >= 0 and age <= hold
		if ghost.visible:
			# 残像は過去フレームの跡ではなく、個別に補間する。元のEXの表示位置を起終点に使う。
			var k := float(age) / hold
			ghost.position = from.position.lerp(to.position, k)
			ghost.size = from.size.lerp(to.size, k)
			ghost.modulate.a8 = roundi(lerpf(start_alpha, target_alpha, k))


func _process(delta: float) -> void:
	if not _items.is_empty():
		advance(delta)


func _texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if not _textures.has(path):
		var texture: Texture2D = null
		if ResourceLoader.exists(path):
			texture = load(path)
		elif FileAccess.file_exists(path):
			var image := Image.load_from_file(ProjectSettings.globalize_path(path))
			if image != null:
				texture = ImageTexture.create_from_image(image)
		_textures[path] = texture
	return _textures[path]
