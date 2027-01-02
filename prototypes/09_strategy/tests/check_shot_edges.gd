# TASK-3284　技の透明な縁をGodotの標準処理とバイト単位で照合する。
extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")

func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3284
	var enabled := ClassDB.class_has_method(&"TerrainNative", &"extend_sprite_edges")
	var times := [0, 0]
	for j in 96:
		var w: int = [1, 2, 15, 16, 17, 37, 64, 448][j % 8]
		var h := 96 if w >= 37 else 16
		var pixels := PackedByteArray()
		pixels.resize(w * h * 4)
		for i in w * h:
			for c in 3:
				pixels[i * 4 + c] = rng.randi() % 256
			var alpha: int = [0, 1, 19, 20, 21, 254, 255][rng.randi() % 7]
			if j % 3 == 0:
				alpha = 255 if i % 17 == 0 else 0
			pixels[i * 4 + 3] = alpha
		var image := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, pixels)
		var ref := image.duplicate() as Image
		var actual := image.duplicate() as Image
		var begin := Time.get_ticks_usec()
		ref.fix_alpha_edges()
		times[0] += Time.get_ticks_usec() - begin
		begin = Time.get_ticks_usec()
		var handled: bool = enabled and ClassDB.class_call_static(&"TerrainNative", &"extend_sprite_edges", actual)
		if not handled:
			actual.fix_alpha_edges()
		times[1] += Time.get_ticks_usec() - begin
		if handled != (enabled and w * h >= 256) or ref.get_data() != actual.get_data():
			print("縁の不一致 ", j)
			quit(1)
			return
		# 呼び出し側は従来と同じく二値透過の場合だけ処理する。
		var expected := ref.get_data() if image.detect_alpha() == Image.ALPHA_BIT else pixels
		Looks._prepare_alpha_edges(image)
		if image.get_data() != expected:
			print("適用条件の不一致 ", j)
			quit(2)
			return
	if enabled:
		for other in [Image.create(32, 32, true, Image.FORMAT_RGBA8), Image.create(32, 32, false, Image.FORMAT_RGB8)]:
			var before: PackedByteArray = other.get_data()
			if ClassDB.class_call_static(&"TerrainNative", &"extend_sprite_edges", other) or before != other.get_data():
				quit(3)
				return
	print("縁の比較96件 C++ ", enabled, " 合計μs ", times)
	quit()
