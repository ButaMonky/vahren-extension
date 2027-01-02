# GPU上の切り出しで使う透明区画を、同じ矩形をCPUで切った結果と照合する。
extends SceneTree


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 504
	var tested := 0
	for size: Vector2i in [Vector2i(1,1), Vector2i(9,17), Vector2i(383,89), Vector2i(1025,519)]:
		for k in 5:
			var img := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
			if k == 1: img.fill(Color.WHITE)
			if k >= 2:
				# 透明と区別できる最も薄い画素。点の密度とコマの境界を変える。
				for j in [1,1,2,101,5019][k]:
					img.set_pixel(rng.randi_range(0,size.x-1),rng.randi_range(0,size.y-1),Color(1,1,1,1.0/255))
			var bits := TerrainNative.shot_alpha_bits(img)
			if bits.size() != (size.x*size.y+7) >> 3:
				quit(2)
				return
			for j in 50:
				var w := rng.randi_range(1,mini(512,size.x))
				var h := rng.randi_range(1,mini(512,size.y))
				var frame := Rect2i(rng.randi_range(0,size.x-w),rng.randi_range(0,size.y-h),w,h)
				var actual := TerrainNative.shot_frame_coverage(bits,size,frame)
				var expected := TerrainNative.shot_coverage(img.get_region(frame))
				if actual != expected:
					print("透明区画に差 ",size,k,frame)
					quit(3)
					return
				tested += 1
			for rect: Rect2i in [Rect2i(-1,0,1,1),Rect2i(0,0,0,1),Rect2i(size.x,0,1,1),Rect2i(0,0,513,1)]:
				if not TerrainNative.shot_frame_coverage(bits,size,rect).is_empty():
					quit(4)
					return
	var rgb := Image.create_empty(3,2,false,Image.FORMAT_RGB8)
	if not TerrainNative.shot_alpha_bits(rgb).is_empty() or not TerrainNative.shot_frame_coverage(
			PackedByteArray(),Vector2i(3,2),Rect2i(0,0,3,2)).is_empty():
		quit(5)
		return
	print("透明区画一致 ",tested)
	quit()
