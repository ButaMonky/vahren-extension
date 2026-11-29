# 隣り合う地形の組み合わせに応じて、地面の縁に色を重ねる。
extends RefCounted

const DIRECTIONS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
var _pairs := {}
var _strips: Array = [[], [], [], []]


func setup(tile_size: Vector2i) -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/terrain_edges.json"))
	for rule in config.rules:
		var tint := Color(String(rule.color))
		for surface in config.groups[rule.surface]:
			if not _pairs.has(surface):
				_pairs[surface] = {}
			for neighbor in config.groups[rule.neighbor]:
				_pairs[surface][neighbor] = [tint, int(rule.density)]
	for y in tile_size.y:
		for x in tile_size.x:
			var dx := (x + 0.5) / tile_size.x
			var dy := (y + 0.5) / tile_size.y
			var u := dx + dy - 0.5
			var v := dy - dx + 0.5
			if minf(u,v) < 0 or maxf(u,v) > 1:
				continue
			var distances := [u, 1-u, v, 1-v]
			for side in 4:
				if distances[side] < 0.16:
					_strips[side].append(Vector2i(x, y))


# 高さが同じ隣だけを調べ、透明部分と崖面はそのままにする。
func paint(img: Image, map, chunk: int, tile: Vector2i) -> void:
	var span := img.get_size() / tile
	var width:int=map.width
	var height:int=map.height
	var heights:PackedInt32Array=map.heights
	var terrain:Array=map.terrain
	var across := ceili(float(width) / span.x)
	var origin := Vector2i(chunk % across, chunk / across) * span
	for y in range(origin.y, mini(height, origin.y + span.y)):
		for x in range(origin.x, mini(width, origin.x + span.x)):
			var cell := Vector2i(x, y)
			var index:=y*width+x
			var id: String = map.cover.get(index, terrain[index])
			if not _pairs.has(id):
				continue
			var pairs: Dictionary = _pairs[id]
			for side in 4:
				var neighbor: Vector2i = cell + DIRECTIONS[side]
				if neighbor.x<0 or neighbor.x>=width or neighbor.y<0 or neighbor.y>=height:
					continue
				var n:=neighbor.y*width+neighbor.x
				var neighbor_id: String = map.cover.get(n, terrain[n])
				if heights[n]!=heights[index] or not pairs.has(neighbor_id):
					continue
				var rule: Array = pairs[neighbor_id]
				var offset := (cell - origin) * tile
				for pixel: Vector2i in _strips[side]:
					if posmod(hash(Vector4i(x, y, pixel.x, pixel.y)), 100) >= int(rule[1]):
						continue
					var pos := offset + pixel
					var c := img.get_pixelv(pos)
					if c.a > 0.0:
						var tinted := c.lerp(rule[0], 0.64)
						tinted.a = c.a
						img.set_pixelv(pos, tinted)
