# 演出の中の選択画面（帯 choice）段階B：止まっている間の選び方。
# カーソルの動き・マウスの当たり・決めた後の行き先と結果を、画面なしで計算する。
extends RefCounted

const Choice := preload("cutscene_choice.gd")
const HIT_PADDING := 8.0


# 止まっている間の選択の状態。
class Session:
	var band := ""
	var cursor := 0
	var selected := -1
	var timer := 0.0
	var wait := 0.0

	func is_decided() -> bool:
		return selected >= 0


static func open(track: Dictionary) -> Session:
	var session := Session.new()
	session.band = String(track.get("id", ""))
	var properties := Choice.filled_properties(track.get("properties", {}))
	session.cursor = clampi(int(properties.default_index), 0, maxi(0, track.get("items", []).size() - 1))
	return session


# 結果の名前（空なら帯の id）。
static func result_name(track: Dictionary) -> String:
	var name := String(track.get("properties", {}).get("result_name", ""))
	return name if not name.is_empty() else String(track.get("id", ""))


# 決めた項目が「選んだ」の見た目へ変わる秒数（そのあいだ止まったまま）。
static func selected_seconds(track: Dictionary, index: int) -> float:
	return float(Choice.filled_item(track.items[index]).looks.selected.duration)


# 項目の中心（舞台の座標）。pose は帯のその時刻の設定（x・y のずらしを含む）。
static func centers(track: Dictionary, pose: Dictionary) -> Array[Vector2]:
	var shift := Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0)))
	var result: Array[Vector2] = []
	for entry: Dictionary in track.get("items", []):
		var look: Dictionary = Choice.filled_item(entry).looks.normal
		result.append(Vector2(float(look.x), float(look.y)) + shift)
	return result


# 矢印キーの向き dir（単位ベクトル）で一番近い項目。無ければ今のまま。
static func neighbor(points: Array[Vector2], from: int, dir: Vector2) -> int:
	var best := from
	var best_score := INF
	for index in points.size():
		if index == from:
			continue
		var delta := points[index] - points[from]
		var along := delta.dot(dir)
		if along <= 0.0:
			continue
		var score := along + 2.0 * absf(delta.cross(dir))
		if score < best_score:
			best_score = score
			best = index
	return best


# 点 point（舞台の座標）に当たる項目。重なれば後ろの項目（手前に描かれる）を優先。無ければ -1。
static func item_at(track: Dictionary, pose: Dictionary, point: Vector2) -> int:
	var shift := Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0)))
	var font := float(Choice.filled_properties(track.get("properties", {})).font_size)
	var items: Array = track.get("items", [])
	for index in range(items.size() - 1, -1, -1):
		var item := Choice.filled_item(items[index])
		var look: Dictionary = item.looks.normal
		var size := Vector2(float(item.plate.width), float(item.plate.height))
		if size.x <= 0.0 or size.y <= 0.0:
			size = Vector2(maxf(font * String(item.label).length(), font), font * 1.4)
		var scale := float(look.scale)
		var center := Vector2(float(look.x), float(look.y)) + shift
		var local := (point - center).rotated(-deg_to_rad(float(look.rotation))) / scale
		if absf(local.x) <= size.x * 0.5 + HIT_PADDING and absf(local.y) <= size.y * 0.5 + HIT_PADDING:
			return index
	return -1
