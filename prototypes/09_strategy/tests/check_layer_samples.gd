# 同じ入力で従来の順次更新と比較。境界、片方向、重複セル、更新数の違いを含める。
extends SceneTree

func _initialize():
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var a = ClassDB.instantiate("BattleNative")
	var b = ClassDB.instantiate("BattleNative")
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
	for sim in [a,b]:
		sim.set_map(96,96,h,w,c,f)
		sim.set_traversal(border,up,down)
		for j in COUNT:
			sim.set_move_layer(j+2,2,w,c,speed)
		sim.set_cells(PackedInt32Array([0]),h.slice(0,1),w.slice(0,1),c.slice(0,1),f.slice(0,1))
	var times = [0,0]
	for trial in 36:
		var cells := PackedInt32Array()
		for i in [32,128,399,401][trial%4]:
			cells.append(rng.randi_range(0,n-1))
		var elevations := PackedInt32Array()
		var feet := PackedByteArray()
		var costs := PackedInt32Array()
		var groups := PackedInt32Array()
		for i in cells:
			elevations.append(rng.randi_range(0,8))
			feet.append(rng.randi_range(0,1))
			costs.append(10)
			groups.append(rng.randi_range(0,5))
		for sim in [a,b]:
			sim.set_cells(cells,elevations,feet,costs,f.slice(0,cells.size()))
		var samples := []
		var rows = []
		for k in COUNT:
			var walk := PackedByteArray()
			var weight := PackedInt32Array()
			var mult := PackedFloat32Array()
			for i in cells:
				walk.append(rng.randi_range(0,1))
				weight.append(rng.randi_range(10,50))
				mult.append(rng.randf_range(0.5,1.5))
			samples.append_array([walk.slice(0,6),weight.slice(0,6),mult.slice(0,6)])
			for i in groups.size():
				walk[i]=samples[k*3][groups[i]]
				weight[i]=samples[k*3+1][groups[i]]
				mult[i]=samples[k*3+2][groups[i]]
			rows.append_array([walk,weight,mult])
		if trial == 0:
			var invalid = groups.duplicate()
			for value in [-1,6,100000]:
				invalid[-1] = value
				if b.set_layer_samples(cells,samples,invalid):
					quit(15)
					return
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
			elif not b.set_layer_samples(cells,samples,groups):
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
		print("HASH ",trial," ",hash(checkpoint)," ",hash(a.get_regions(2)))
		if trial == 35:
			var before = b.get_regions(2)
			b.set_traversal(border,up,down)
			if b.set_layer_group(cells,rows) or b.get_regions(2) != before:
				quit(8)
				return
			for k in COUNT:
				b.set_layer_cells(k+2,cells,rows[k*3],rows[k*3+1],rows[k*3+2])
				if a.get_regions(k+2) != b.get_regions(k+2):
					quit(9)
					return
			b.set_under_grid(PackedInt32Array([0]),PackedInt32Array([0]),COUNT+2,w.slice(0,COUNT+2),c.slice(0,COUNT+2),speed.slice(0,COUNT+2))
			if b.set_layer_group(cells,rows):
				quit(10)
				return
	print("OK 432 region arrays 3981312 cells ", times)
	quit()
