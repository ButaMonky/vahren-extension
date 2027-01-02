# 同じ入力で従来の順次更新と比較。境界、片方向、重複セル、更新数の違いを含める。
extends SceneTree

func _initialize():
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var a
	var b
	var n = 96 * 96
	var h = PackedInt32Array()
	var w = PackedByteArray()
	var c = PackedInt32Array()
	var f = PackedInt32Array()
	var speed = PackedFloat32Array()
	var border = PackedByteArray()
	for i in n:
		h.append(rng.randi_range(0, 4))
		w.append(1 if rng.randf() < 0.87 else 0)
		c.append(10)
		f.append(0)
		speed.append(1.0)
		border.append(0 if rng.randf() < 0.91 else 8)
	const COUNT = 12
	var up := PackedInt32Array()
	up.resize(COUNT+2)
	up.fill(2)
	var down = up.duplicate()
	down[4] = 4
	# 高さと穴の変更。11層の順次処理と12層の並列処理で共通の区域を照合する。
	var serial = ClassDB.instantiate("BattleNative")
	var parallel = ClassDB.instantiate("BattleNative")
	for sim in [serial,parallel]:
		sim.set_map(96,96,h,w,c,f)
		sim.set_traversal(border,up,down)
		for j in range(COUNT-1 if sim == serial else COUNT):
			sim.set_move_layer(j+2,2,w,c,speed)
		sim.set_cells(PackedInt32Array([0]),h.slice(0,1),w.slice(0,1),c.slice(0,1),f.slice(0,1))
	for size0 in [1,7,31,2]:
		var points := PackedInt32Array()
		for j in size0:
			points.append(4656+j)
		var heights := h.slice(0,size0)
		heights.fill(size0)
		var feet := w.slice(0,size0)
		feet.fill(2 if size0 == 7 else 1)
		for sim in [serial,parallel]:
			sim.set_cells(points,heights,feet,c.slice(0,size0),f.slice(0,size0))
		for mt in range(2,COUNT+1):
			if serial.get_regions(mt).size() != n or serial.get_regions(mt) != parallel.get_regions(mt):
				quit(15)
				return
	var times = [0,0]
	for trial in 44:
		if trial == 0 or trial == 36:
			b = ClassDB.instantiate("BattleNative")
			a = ClassDB.instantiate("BattleNative")
			for sim in [a,b]:
				sim.set_map(96,96,h,w,c,f)
				sim.set_traversal(border,up,down)
				for j in COUNT:
					sim.set_move_layer(j+2,2,w,c,speed)
				sim.set_cells(PackedInt32Array([0]),h.slice(0,1),w.slice(0,1),c.slice(0,1),f.slice(0,1))
		var cells := PackedInt32Array()
		var size = [32,128,399,401][trial%4] if trial < 36 else [1,2,4,7,8,16,31,1][trial-36]
		for i in size:
			cells.append(rng.randi_range(0,n-1))
		var rows = []
		for k in COUNT:
			var walk := PackedByteArray()
			var weight := PackedInt32Array()
			var mult := PackedFloat32Array()
			for i in cells:
				walk.append(rng.randi_range(0,1))
				weight.append(rng.randi_range(10,50))
				mult.append(rng.randf_range(0.5,1.5))
			rows.append_array([walk,weight,mult])
		if trial == 0:
			if b.set_layer_group(cells, rows.slice(0,6)) or b.set_layer_group(cells, rows.slice(0,9)):
				quit(5)
				return
			var bad = rows.duplicate()
			bad[-1] = PackedFloat32Array()
			if b.set_layer_group(cells,bad) or b.set_layer_group(cells.slice(0,1),rows):
				quit(2)
				return
			# 不成立時に先頭の層も書き換わっていないこと。
			for k in COUNT:
				if a.get_regions(k+2) != b.get_regions(k+2):
					quit(6)
					return
			if a.capture_checkpoint() != b.capture_checkpoint():
				quit(11)
				return
			var incomplete = ClassDB.instantiate("BattleNative")
			incomplete.set_map(96,96,h,w,c,f)
			incomplete.set_move_layer(COUNT+1,2,w,c,speed)
			if incomplete.set_layer_group(cells,rows):
				quit(7)
				return
			incomplete.set_layer_cells(2,cells,rows[0],rows[1],rows[2])
		for j in [0,1]:
			var method = j ^ (trial % 2)
			var begin = Time.get_ticks_usec()
			if method == 0:
				for k in COUNT:
					a.set_layer_cells(k+2,cells,rows[k*3],rows[k*3+1],rows[k*3+2])
			elif not b.set_layer_group(cells,rows):
				quit(3)
				return
			times[method] += Time.get_ticks_usec()-begin
		for k in COUNT:
			if a.get_regions(k+2).size() != n or a.get_regions(k+2) != b.get_regions(k+2):
				print("MISMATCH ",trial," ",k)
				quit(4)
				return
		# 途中保存には各移動層の通行、費用、速度も入る。
		var checkpoint = a.capture_checkpoint()
		if checkpoint.is_empty() or checkpoint != b.capture_checkpoint():
			quit(12)
			return
		if trial >= 36:
			# 同じ通行情報の再送。費用と速度だけを変更し、順次更新と比較。
			for k in COUNT:
				rows[k*3+1].fill(17)
				rows[k*3+2].fill(0.75)
				a.set_layer_cells(k+2,cells,rows[k*3],rows[k*3+1],rows[k*3+2])
			if not b.set_layer_group(cells,rows) or a.capture_checkpoint() != b.capture_checkpoint():
				quit(13)
				return
			if size == 1:
				# 完全な再送と、並列切替の直前・直後。
				for changed in [0,2,3]:
					for k in COUNT:
						if k < changed:
							rows[k*3][0] = 1 - rows[k*3][0]
						a.set_layer_cells(k+2,cells,rows[k*3],rows[k*3+1],rows[k*3+2])
					if not b.set_layer_group(cells,rows) or a.capture_checkpoint() != b.capture_checkpoint():
						quit(16)
						return
					for k in COUNT:
						if a.get_regions(k+2) != b.get_regions(k+2):
							quit(17)
							return
			var indices := PackedInt32Array()
			indices.resize(size)
			if b.set_layer_samples(cells,rows,indices):
				quit(14)
				return
		if trial == 35 or trial == 43:
			var before = b.get_regions(2)
			# 少数マスの部分更新は区域番号を維持するため、再採番時は両方とも同じ条件で比較。
			if trial == 43:
				a.set_traversal(border,up,down)
			b.set_traversal(border,up,down)
			if b.set_layer_group(cells,rows) or b.get_regions(2) != before:
				quit(8)
				return
			for k in COUNT:
				if trial == 43:
					a.set_layer_cells(k+2,cells,rows[k*3],rows[k*3+1],rows[k*3+2])
				b.set_layer_cells(k+2,cells,rows[k*3],rows[k*3+1],rows[k*3+2])
				if a.get_regions(k+2) != b.get_regions(k+2):
					quit(9)
					return
			b.set_under_grid(PackedInt32Array([0]),PackedInt32Array([0]),COUNT+2,w.slice(0,COUNT+2),c.slice(0,COUNT+2),speed.slice(0,COUNT+2))
			if b.set_layer_group(cells,rows):
				quit(10)
				return
	print("OK 528 region arrays 4866048 cells ", times)
	quit()
