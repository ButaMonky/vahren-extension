# 作者のGPU粒子設定を持ち込む前に、入力と素材の失敗を確認する。
extends SceneTree

const Particles := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var malformed := [
		["空の発生数のキー", {"rate_keys": [[]]}],
		["成分が足りない位置のキー", {"position_keys": [[0, 1]]}],
		["キーの時間が逆", {"position_keys": [[1, 0, 0], [0, 0, 0]]}],
		["球の場が配列ではない", {"spheres": 1}],
		["球の座標が文字", {"spheres": [{"x": "near"}]}],
		["有限ではない値", {"duration": INF}],
		["大きすぎる寿命のばらつき", {"life_random": 100000.0}],
		["長さが大きすぎる", {"duration": 100000.0, "rate": 0.0}],
		["子の尾の発生数が大きすぎる", {"children": {"rate": 1e30}}],
		["子の寿命が不正", {"children": {"life": -1}}],
		["画像以外を地図に指定", {"emitter": {"kind": "image", "maps": {"image": "res://scenes/main.tscn"}}}],
		["画像以外を粒に指定", {"shape": "sprite", "sprite": "res://project.godot"}],
		["曲線の値が文字", {"size_over_life": [[0.5, "large"]]}],
	]
	for item: Array in malformed:
		_check(not Particles.validate(item[1]).is_empty(), item[0] + "を理由とともに拒否")
	_check(Particles.validate({"rate_keys": [[0, 0], [1, 200]], "position_keys": [[0, 20, 30]]}).is_empty(), "有効な発生数と位置のキー")
	_check_assets()
	print("GPU粒子の設定　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 同じ装置の画像を差し替え、子の粒にも元絵が渡ることを確認する。
func _check_assets() -> void:
	var particle := Particles.new()
	root.add_child(particle)
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var original := ImageTexture.create_from_image(image)
	image.fill(Color.BLACK)
	var replacement := ImageTexture.create_from_image(image)
	var settings := {"emitter": {"kind": "image", "step": 4, "maps": {"image": "mask.png", "size": 100}},
		"children": {"mode": "end", "count": 1, "shape": "sprite", "sprite": "source"}}
	if Particles.validate({"rate_keys": [[]]}).is_empty():
		particle.free()
		return
	var resolve := func(_path: String) -> Texture2D: return replacement
	var result: Variant = particle.call("setup", settings, original, resolve)
	_check(result == "" and particle.count == 4 and particle._births[0][5] == 0.0, "別のPNGの明るさを粒の大きさに使う")
	var child = particle._children
	_check(child != null and child.count == 4 and child._material.get_shader_parameter("sprite") == original, "子の粒が元絵を使う")
	var before := particle.count
	var failed_load: Variant = particle.call("setup", settings, original)
	_check(failed_load is String and not failed_load.is_empty() and particle.count == before, "欠損したPNGの理由を返し表示中の粒を維持")
	var replaced: Variant = particle.call("setup", settings, replacement, resolve)
	_check(replaced == "" and particle._children._material.get_shader_parameter("sprite") == replacement, "元絵を差し替えると子の絵も変わる")
	var file := "user://gpu_map_%d.png" % Time.get_ticks_usec()
	if _check(image.save_png(file) == OK, "判定用のPNGを保存"):
		var disc := settings.duplicate(true)
		disc.emitter.maps.image = file
		_check(particle.setup(disc, original).is_empty() and particle._births[0][5] == 0.0, "保存した黒いPNGを作品素材として使う")
		image.fill(Color.WHITE)
		_check(image.save_png(file) == OK and particle.setup(disc, original).is_empty()
			and particle._births[0][5] == 1.0, "同じ場所のPNGを差し替えると判定が更新される")
		DirAccess.remove_absolute(file)
	var start := Time.get_ticks_msec()
	_check(particle.setup({"behavior": "explode", "count": 3, "life": 120, "children": {"mode": "trail", "rate": 1000}}).is_empty()
		and particle._children.count == Particles.MAX_PARTICLES, "寿命120秒の親3粒でも尾は上限で止まる")
	print("上限までの子の粒を準備：%d ms" % (Time.get_ticks_msec() - start))
	particle.free()


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + message)
	return ok
