# 置いた物の「一組」（地図の物の group）。露店の敷物・商品・机・看板・明かりなどを一組にして、まとめて選ぶ・動かす・写す・回す。
#   一組は選び方だけの印で、物ごとの当たり・壊れ方・体力はそれぞれの物のまま（一つ壊れても他は残る）。
#   組み物（プレハブ）を置くと一組になる。地図の画面で選んだ物を一組にしたり、ほどいたりできる。
#   写して貼ったときは、新しい一組として別の名前を付け直す（元の組と混ざらない）。
extends RefCounted


# ob と同じ一組の物の番号（一組でなければ ob だけ）。objects：地図の物の配列
static func members(objects: Array, index: int) -> Array[int]:
	var out: Array[int] = []
	if index < 0 or index >= objects.size(): return out
	var g := String((objects[index] as Dictionary).get("group", ""))
	if g == "":
		out.append(index)
		return out
	for k in objects.size():
		if String((objects[k] as Dictionary).get("group", "")) == g: out.append(k)
	return out


# 地図で使っていない一組の名前（prefix：組み物の ID など、分かりやすい頭）
static func new_id(objects: Array, prefix := "g") -> String:
	var used := {}
	for ob: Dictionary in objects: used[String(ob.get("group", ""))] = true
	var n := 1
	while used.has("%s#%d" % [prefix, n]): n += 1
	return "%s#%d" % [prefix, n]


# 新しく置いた物（new_objects）の一組の名前を、元の組ごとに新しい名前へ付け替える（写した組が元の組と混ざらない）
static func renew(objects: Array, new_objects: Array) -> void:
	var fresh := {}
	for ob: Dictionary in new_objects:
		var g := String(ob.get("group", ""))
		if g == "": continue
		if not fresh.has(g):
			var prefix := g.get_slice("#", 0) if g.contains("#") else "g"
			fresh[g] = new_id(objects, prefix)
			# 次の名前が同じにならないよう、いったん印を付けておく
			ob["group"] = fresh[g]
		ob["group"] = fresh[g]


# 選んだ物が全部同じ一組か（ちょうどその組の全部を選んでいるか）
static func is_whole_group(objects: Array, indices: Array) -> bool:
	if indices.is_empty(): return false
	var g := String((objects[indices[0]] as Dictionary).get("group", ""))
	if g == "": return false
	var all := members(objects, int(indices[0]))
	if all.size() != indices.size(): return false
	for k in indices:
		if not all.has(int(k)): return false
	return true


# 物を押したときに選ぶ物：一打目は組の全部、組の全部を選んだまま同じ所をもう一度押すと、押した物だけ
static func click(objects: Array, hit: int, selected: Array, same_spot: bool) -> Array[int]:
	if same_spot and is_whole_group(objects, selected) and selected.size() > 1:
		var one: Array[int] = [hit]
		return one
	return members(objects, hit)
