# #1218：演出タイムラインで帯を動かす・端を伸縮するとき、Shift の吸着先に目印（普通の目印・クリック待ち）を加える。
# 帯の端の近く（threshold 秒以内）に目印があれば、目盛りより先にその目印の時刻へぴったり合わせる。
# ここは「どの目印に合わせるか」を決めるだけで、作品のデータは変えない。
extends RefCounted

const Clock := preload("cutscene_clock.gd")


# edges（今の端の位置。帯全体なら [開始, 終了]、片方の端ならその1つ）のどれかに最も近い目印を選ぶ。
# 結果は {"edge": edges の番号, "index": 目印の番号, "time": 目印の時刻, "name": 名前, "stop": クリック待ちか}。
# threshold より遠ければ {}。同じ距離なら、早い時刻・小さい番号・前の端の順に選び、結果が入力の並びで揺れないようにする。
static func nearest(markers: Array, edges: PackedFloat64Array, threshold: float) -> Dictionary:
	var best := {}
	var best_distance := INF
	for edge in edges.size():
		for index in markers.size():
			var marker: Dictionary = markers[index]
			var at := float(marker.get("time", 0.0))
			var distance := absf(at - edges[edge])
			if distance > threshold:
				continue
			if not best.is_empty() and not _better(distance, at, index, edge, best_distance, best):
				continue
			best_distance = distance
			best = {"edge": edge, "index": index, "time": at, "name": String(marker.get("name", "")),
				"stop": marker.get("kind") == Clock.KIND_STOP}
	return best


# 吸着先をガイドに書く文。目盛りへの吸着と見分けられるよう、目印の種類と名前を出す。
static func label(snap: Dictionary) -> String:
	if snap.is_empty():
		return ""
	return "%s『%s』（%.3f秒）に吸着" % ["クリック待ち" if snap.stop else "目印", snap.name, float(snap.time)]


# 距離 → 時刻 → 目印の番号 → 端の番号 の順に比べる。
static func _better(distance: float, at: float, index: int, edge: int, best_distance: float, best: Dictionary) -> bool:
	if absf(distance - best_distance) > 1.0e-12:
		return distance < best_distance
	if at != float(best.time):
		return at < float(best.time)
	if index != int(best.index):
		return index < int(best.index)
	return edge < int(best.edge)
