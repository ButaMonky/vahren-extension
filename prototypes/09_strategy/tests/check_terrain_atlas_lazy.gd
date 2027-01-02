extends SceneTree

# 境界をまたぐ更新の前後で、先に全区画を読む場合と一部だけ読む場合を比べる。
func _initialize() -> void:
	var eager = ClassDB.instantiate("TerrainNative")
	var lazy = ClassDB.instantiate("TerrainNative")
	var tiles := []
	for i in 48:
		var tile := PackedByteArray()
		tile.resize(32*16*4)
		for p in tile.size():
			tile[p] = (p*37+i*53+17)%256
		tiles.append(tile)
	var checks := 0
	var digest := 0
	for size in [Vector2i(35,19),Vector2i(17,17),Vector2i(35,19)]:
		var n: int = size.x*size.y
		var hs := PackedInt32Array()
		var ls := PackedInt32Array()
		var flags := PackedByteArray()
		for i in n:
			hs.append((i*13)%7)
			ls.append((i+checks)%3)
			flags.append(int(i%11==0))
		for mesh in [eager,lazy]:
			mesh.setup(size.x,size.y,32,16,1.0,4,0,hs,ls,flags,PackedByteArray([0,1,0]),tiles)
		var chunks: PackedInt32Array = eager.take_dirty_chunks()
		if chunks.is_empty() or chunks != lazy.take_dirty_chunks(): quit(1); return
		for k in chunks:
			var old: PackedByteArray = eager.chunk_data(0,k)
			if old.size()!=32*16*16*16*4 or old.count(0)==old.size(): quit(2); return
			if k%2==0 and lazy.chunk_data(0,k)!=old: quit(3); return
		for step in 3:
			var cells := PackedInt32Array([0,15,16,15*size.x+15,16*size.x+16,n-1])
			for mesh in [eager,lazy]:
				mesh.update_cells(cells,PackedInt32Array([2,7,0,step,10,0]),PackedInt32Array([0,1,2,step,2,step]),PackedByteArray([0,0,1,0,1,0]))
			if eager.take_dirty_chunks()!=lazy.take_dirty_chunks(): quit(4); return
			for kind in [1,2,0]:
				if step==0 and kind==0: continue
				for k in chunks:
					var pixels: PackedByteArray = lazy.chunk_data(kind,k)
					if pixels!=eager.chunk_data(kind,k): quit(5); return
					digest = hash([digest,hash(pixels)])
					checks+=1
	print("ATLAS ",checks," ",digest)
	quit()
