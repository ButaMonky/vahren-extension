# 等角の橋の奥側で柱と手すりの輪郭を読み、同じ模様が手前に続く部分だけを深度に使う。
# 元絵の色と透明度は変更しない。左右どちらへ延びる橋も同じ判定。
extends RefCounted

var _textures := {}


func clear() -> void:
	_textures.clear()


func draw(canvas: CanvasItem, img: Image, at: Vector2, ob: Dictionary) -> void:
	if not ob.def.get("walkable", false) or ob.get("state", "") not in ["", "normal"]: return
	if ob.has("holes231") or ob.has("prefab_pose") or ob.get("lift", ob.def.get("lift", 0)) != 0: return
	if ob.get("angle", 0.0) != 0.0 or ob.get("scale", 1.0) != 1.0: return
	var cells: Array = ob.def.get("cells", [])
	if cells.size() < 8 or img.get_width() < 80 or img.get_width() > 1024: return
	# 画像と定義の組でキャッシュ。同じ連番のコマへ戻っても再走査しない。
	var id := img.get_instance_id()
	if not _textures.has(id) or not is_same(_textures[id][2], cells):
		var size := _extent(cells)
		var mask: Image = null
		if size != Vector2i.ZERO and absi(img.get_width() - (size.x + size.y) * 16) <= 16:
			mask = detect(img, size)
		_textures[id] = [ImageTexture.create_from_image(mask) if mask != null else null, size, cells]
	var entry: Array = _textures[id]
	if entry[0] == null: return
	var end := Vector2i(ob.x, ob.y) + Vector2i(entry[1])
	if end.x < 0 or end.y < 0 or end.x > 2047 or end.y > 2047: return
	# object_depth の手前角。各列の奥行きは斜辺に沿って変わる。
	var anchor: Array = ob.def.get("anchor",[0.5,0.5])
	# 自分の絵の比較余裕（上限4）より前へ書くと、板自体が欠ける。
	if end.x + end.y > int(ob.x) + int(ob.y) + float(anchor[0]) + float(anchor[1]) + 3.1: return
	var high := 128 + (end.x >> 8) + ((end.y >> 8) << 3)
	canvas.draw_texture(entry[0], at, Color((end.x & 255) / 255.0, (end.y & 255) / 255.0, high / 255.0))


static func _extent(cells: Array) -> Vector2i:
	var hi := Vector2i.ZERO
	for cell in cells:
		if cell[0] < 0 or cell[1] < 0: return Vector2i.ZERO
		hi = hi.max(Vector2i(cell[0], cell[1]) + Vector2i.ONE)
	return hi if hi.x * hi.y == cells.size() else Vector2i.ZERO


static func detect(img: Image, size: Vector2i) -> Image:
	if img.is_compressed() or img.get_height() > 640: return null
	var mask := Image.create_empty(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	# 深度シェーダーはアルファだけを読む。
	mask.fill(Color.TRANSPARENT)
	var right := _side(img, mask, size.x, size.y, 1)
	var left := _side(img, mask, size.y, size.x, -1)
	return mask if right or left else null


static func _side(img: Image, mask: Image, across: int, along: int, direction: int) -> bool:
	if across < 2 or along < 4: return false
	var span := along * 16
	var w := img.get_width()
	var h := img.get_height()
	var start := 0 if direction > 0 else w - 1
	var tops := PackedInt32Array()
	var levels := PackedInt32Array()
	for i in mini(span, w):
		var x := start + direction * i
		var y := maxi(0, (span-i)/2 - 32)
		while y < h and img.get_pixel(x,y).a < 0.75: y += 1
		tops.append(y)
		if y < h and i >= span/5 and i < span-span/5: levels.append(y + i/2)
	if levels.size() < span * 0.55: return false
	levels.sort()
	var base := levels[levels.size()*4/5]
	var relief := base - levels[levels.size()/10]
	if relief < 2 or relief > 18: return false
	# 対岸の同じ色が連なる平行移動を探索。床の模様だけの一致を避ける。
	var best := 0
	var shift := 0
	for dx in range(across*16-24, across*16+3, 2):
		var score := 0
		for i in range(4, mini(span-4, w-dx), 2):
			var x := start + direction*i
			var y := tops[i]
			if y + dx/2 + 4 > h: continue
			for j in 4:
				var c := img.get_pixel(x,y+j)
				if c.a > 0.75 and c == img.get_pixel(x+direction*dx,y+j+dx/2): score += 1
		if score > best:
			best = score
			shift = dx
	if best < span * 0.65: return false
	var pixels := PackedVector2Array()
	for i in mini(span, w-shift):
		var x := start + direction*i
		var tx := x + direction*shift
		var dy := shift/2
		var y := tops[i]
		if y + dy >= h or y + i/2 > base + 2: continue
		for j in range(y, mini(h-dy, base-i/2+12)):
			var c := img.get_pixel(x,j)
			if c.a < 0.75 or c != img.get_pixel(tx,j+dy): break
			pixels.append(Vector2(tx,j+dy))
	if pixels.size() < span: return false
	for pixel in pixels:
		mask.set_pixelv(Vector2i(pixel),Color.WHITE)
	return true
