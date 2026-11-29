# TASK-043。非対称な六マスを使い、画面の入力と公開関数を別々に確かめる。
extends SceneTree

const SRC := Rect2i(4, 5, 3, 2)
const DST := Vector2i(12, 10)
const GROUND := [
	["dirt", 10, 0], ["forest", 30, 1], ["rock", 50, 1],
	["water", 70, 1], ["sand", 90, 0], ["snow", 110, 0],
]
const STRAIGHT := [0, 1, 2, 3, 4, 5]
const CLOCKWISE := [3, 0, 4, 1, 5, 2]
const HORIZONTAL := [2, 1, 0, 5, 4, 3]
const VERTICAL := [3, 4, 5, 0, 1, 2]
const DEST_HEIGHTS := [60, 20, 40, 80, 100, 5]
const NORMAL := {"terrain": true, "height": true, "edge": true, "objects": true, "mix": "replace", "offset": 0}

var ed
var selection
var source_tab: int
var other_tab: int
var good := 0
var bad := 0


func check(label: String, got, want) -> void:
	if got == want:
		good += 1
		print("OK ", label)
	else:
		bad += 1
		print("NG ", label, "　結果=", got, "　期待=", want)


func settle() -> void:
	for i in 3:
		await process_frame


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	await settle()
	root.size = Vector2i(1920, 1080)
	var saved_mouse := root.get_mouse_position()
	ed = load("res://scenes/editor.tscn").instantiate()
	var recent_path := "user://test_clipboard_%s.json" % Crypto.new().generate_random_bytes(12).hex_encode()
	ed.files.recent_path = recent_path
	root.add_child(ed)
	await settle()
	source_tab = ed.new_tab(32, 24)
	ed.set_view_mode("top")
	selection = tool("tool_select")
	# 高さと地形を一緒に写す従来のショートカットを検査する。
	ed.set_mode("height")
	await settle()
	check("範囲選択以外の道具で開始", ed.tools[ed.tool_i] == selection, false)
	if "clipboard" in ed and ed.has_method("paste_at"):
		await test_source()
		await test_other_tab()
		test_layers_and_heights()
		test_bounds_and_mask()
		await test_preview_input()
		test_house_footprint()
	else:
		check("共有のクリップボードと貼り付け関数", false, true)
	root.warp_mouse(saved_mouse)
	ed.queue_free()
	await settle()
	if FileAccess.file_exists(recent_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(recent_path))
	print("切り取りと貼り付けの試験：成功 %d、失敗 %d" % [good, bad])
	quit(0 if bad == 0 else 1)


func tool(script_name: String):
	for item in ed.tools:
		if item.get_script().resource_path.get_file().get_basename() == script_name:
			return item
	return null


func keypress(code: Key, ctrl := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = down
		root.push_input(event, true)
	await settle()


func pointer(pixel: Vector2) -> void:
	root.warp_mouse(pixel)
	var motion := InputEventMouseMotion.new()
	motion.position = pixel
	motion.global_position = pixel
	root.push_input(motion, true)
	await settle()


func mouse_button(pixel: Vector2, index: MouseButton, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pixel
		event.global_position = pixel
		event.button_index = index
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down and index == MOUSE_BUTTON_LEFT else 0
		event.shift_pressed = shift
		event.pressed = down
		root.push_input(event, true)
	await settle()


func pixel_at(cell: Vector2i) -> Vector2:
	return ed.get_canvas_transform() * ed.to_screen(cell.x + 0.5, cell.y + 0.5, 0)


func relative(index: int) -> Vector2i:
	return Vector2i(index % 3, floori(index / 3.0))


func ground_at(cell: Vector2i) -> Array:
	var idx: int = ed.map.idx(cell)
	return [ed.map.terrain[idx], ed.map.heights[idx], ed.map.edge[idx]]


func grounds(origin: Vector2i, size := Vector2i(3, 2)) -> Array:
	var result := []
	for y in size.y:
		for x in size.x:
			result.append(ground_at(origin + Vector2i(x, y)))
	return result


func expected(order: Array) -> Array:
	var result := []
	for index in order:
		result.append(GROUND[index])
	return result


func object_at(id: String, cell: Vector2i) -> Dictionary:
	for ob in ed.map.objects:
		if ob.id == id and Vector2i(ob.x, ob.y) == cell:
			return ob
	return {}


# 選択が空の操作、切り取りの埋め戻し、縁にかかる物、一手の取り消し。
func test_source() -> void:
	var empty: Dictionary = ed.map.to_dict().duplicate(true)
	await keypress(KEY_C, true)
	await keypress(KEY_X, true)
	await keypress(KEY_V, true)
	check("空の範囲・空の写しで操作しても下見も履歴も作らない", [selection.pasting, ed.history.undo_count(), ed.map.to_dict() == empty], [false, 0, true])
	ed.begin_edit()
	for i in GROUND.size():
		var g: Array = GROUND[i]
		ed.set_cell(SRC.position + relative(i), g[0], g[1], g[2])
	ed.place_object("stairs_stone", SRC.position, 7, 0)
	ed.place_object("barrel", SRC.position + Vector2i(1, 1))
	ed.place_object("house", SRC.position + Vector2i(2, 0))
	ed.end_edit("試験の地面と物")
	var before: Dictionary = ed.map.to_dict().duplicate(true)
	selection.rect = SRC
	tool("tool_height")._flat_h = 19
	tool("tool_terrain").current = "meadow"
	await keypress(KEY_C, true)
	check("Ctrl+C でレイヤーの高さ・地形・影響度を写す", [ed.layer_ops.clip.size,ed.layer_ops.clip.heights.size(),ed.layer_ops.clip.terrain[0]], [SRC.size,6,"dirt"])
	check("写す操作は地図も履歴も動かさない", [ed.map.to_dict()==before,ed.history.undo_count()], [true,1])
	ed.clipboard.copy(ed.map,SRC)
	test_transforms()
	await keypress(KEY_X,true)
	check("地図に属する物と岸は切り取りで動かない", [ed.map.objects.size(),ed.map.edge[ed.map.idx(SRC.position)]],[3,GROUND[0][2]])
	check("背景の選択を切り取り、一手戻す",ed.map.h_at(SRC.position),0)
	ed.undo()
	check("背景を完全に復元",ed.map.to_dict(),before)


func check_transform(label: String, clip, size: Vector2i, order: Array, stairs: Vector2i, dir: int, barrel: Vector2i) -> void:
	check(label + "の寸法", clip.size, size)
	var cells := []
	for y in size.y:
		for x in size.x:
			cells.append(clip.tiles.get(Vector2i(x, y)))
	check(label + "の全マス", cells, expected(order))
	var objects := {}
	for ob in clip.objects:
		objects[ob.id] = [ob.pos, ob.get("dir", 0)]
	check(label + "の階段の位置・向きと樽の位置", objects, {"stairs_stone": [stairs, dir], "barrel": [barrel, 0]})


func test_transforms() -> void:
	var clip = ed.clipboard
	check_transform("時計回り一回", clip.rotated(1), Vector2i(2, 3), CLOCKWISE, Vector2i(1, 0), 1, Vector2i(0, 1))
	check_transform("四回転", clip.rotated(4), SRC.size, STRAIGHT, Vector2i.ZERO, 0, Vector2i(1, 1))
	check_transform("左右反転", clip.flipped(true, false), SRC.size, HORIZONTAL, Vector2i(2, 0), 2, Vector2i(1, 1))
	check_transform("回転してから上下反転", clip.rotated(1).flipped(false, true), Vector2i(2, 3), [5, 2, 4, 1, 3, 0], Vector2i(1, 2), 3, Vector2i(0, 1))
	check_transform("上下反転", clip.flipped(false, true), SRC.size, VERTICAL, Vector2i(0, 1), 0, Vector2i(1, 0))
	check_transform("変換の後も元の写し", clip, SRC.size, STRAIGHT, Vector2i.ZERO, 0, Vector2i(1, 1))


func test_other_tab() -> void:
	other_tab = ed.new_tab(32, 24)
	await settle()
	check("別のタブには選択範囲が無い", selection.rect.has_area(), false)
	var before: Dictionary = ed.map.to_dict().duplicate(true)
	check("別のタブに貼った変更マス数", ed.paste_at(DST, NORMAL), 6)
	check("別のタブで相対位置通りに地形・高さ・岸が揃う", grounds(DST), GROUND)
	check("別のタブで相対位置通りに階段と樽を配置", [object_at("stairs_stone", DST).get("h"), object_at("barrel", DST + Vector2i(1, 1)).is_empty(), ed.map.objects.size()], [7, false, 2])
	check("貼り付けは一件で記録名も一致", [ed.history.undo_count(), ed.history.undo_label()], [1, "貼り付け"])
	check("同じ地面と物を同じ場所に重ねると変更ゼロ", ed.paste_at(DST, NORMAL), 0)
	check("同じ写しの貼り直しで履歴は増えない", ed.history.undo_count(), 1)
	ed.undo()
	check("一回の取り消しで貼る前の地図と物に戻る", [ed.map.to_dict() == before, ed.history.undo_count(), ed.history.redo_count()], [true, 0, 1])
	ed.switch_tab(source_tab)
	check("貼った後も元のタブの履歴と物は独立", [ed.history.undo_count(), ed.history.redo_count(), ed.map.objects.size()], [1, 1, 3])
	ed.clipboard.copy(ed.map, SRC)
	ed.switch_tab(other_tab)


func prepare_destination() -> void:
	ed.begin_edit()
	for i in 6:
		ed.set_cell(DST + relative(i), "grass", DEST_HEIGHTS[i], 1)
	ed.end_edit("混ぜ方の貼り先")


func test_layers_and_heights() -> void:
	prepare_destination()
	var opts := {"terrain": false, "height": true, "edge": false, "objects": false}
	for row in [
		["置き換え", "replace", 0, [10, 30, 50, 70, 90, 110], 6],
		["足す", "add", 0, [60, 40, 80, 140, 180, 105], 5],
		["高い方", "max", 0, [60, 30, 50, 80, 100, 110], 3],
		["低い方", "min", 0, [10, 20, 40, 70, 90, 5], 3],
		["上へ三段", "replace", 3, [13, 33, 53, 73, 93, 113], 6],
		["上限", "replace", 220, [230, 250, 255, 255, 255, 255], 6],
		["下限", "replace", -80, [0, 0, 0, 0, 10, 30], 6],
	]:
		opts["mix"] = row[1]
		opts["offset"] = row[2]
		check(row[0] + "で実際に変わったマスの数", ed.paste_at(DST, opts), row[4])
		var want := []
		for height in row[3]:
			want.append(["grass", height, 1])
		check(row[0] + "は高さだけを変える", grounds(DST), want)
		check(row[0] + "で物を外すと一個も増えない", ed.map.objects.size(), 0)
		ed.undo()
	for layer in ["terrain", "edge"]:
		var one := {"terrain": false, "height": false, "edge": false, "objects": false}
		one[layer] = true
		ed.paste_at(DST, one)
		var want := []
		for i in 6:
			want.append([GROUND[i][0] if layer == "terrain" else "grass", DEST_HEIGHTS[i], GROUND[i][2] if layer == "edge" else 1])
		check(("地形" if layer == "terrain" else "岸") + "だけを貼る", grounds(DST), want)
		ed.undo()


func test_bounds_and_mask() -> void:
	var corner := Vector2i(30, 23)
	var guarded: Array[Vector2i] = [corner]
	ed.mask_set(guarded, true)
	var before: Dictionary = ed.map.to_dict().duplicate(true)
	check("はみ出した四マスと守った一マスを除く", ed.paste_at(corner, NORMAL), 1)
	check("地図の縁で一マスだけを書き込む", grounds(corner, Vector2i(2, 1)), [["grass", 4, 0], GROUND[1]])
	check("守ったマスの上に階段を置かない", ed.map.objects.size(), 0)
	ed.undo()
	check("縁の貼り付けを戻すと地図全体が一致", ed.map.to_dict() == before, true)
	var history_before := [ed.history.undo_count(), ed.history.redo_count()]
	check("完全に地図の外なら変更数はゼロ", ed.paste_at(Vector2i(-7, -7), NORMAL), 0)
	check("空振りは地図と元に戻す・やり直しの件数を保つ", [ed.map.to_dict() == before, ed.history.undo_count(), ed.history.redo_count()], [true, history_before[0], history_before[1]])
	var nothing := {"terrain": false, "height": false, "edge": false, "objects": false}
	check("全てのチェックを外した貼り付けは変更ゼロ", ed.paste_at(DST, nothing), 0)
	check("変更ゼロの貼り付けで前回の履歴を再登録しない", [ed.history.undo_count(), ed.history.redo_count()], history_before)
	ed.mask_set(guarded, false)
	ed.switch_tab(source_tab)
	ed.clipboard.copy(ed.map, Rect2i(SRC.position + Vector2i(2, 0), Vector2i(2, 2)))
	ed.switch_tab(other_tab)
	guarded = [DST + Vector2i(1, 1)]
	ed.mask_set(guarded, true)
	var objects_only := {"terrain": false, "height": false, "edge": false, "objects": true}
	ed.paste_at(DST, objects_only)
	check("基準点以外の一マスを守っても家全体を置かない", ed.map.objects.size(), 0)
	ed.mask_set(guarded, false)
	ed.paste_at(Vector2i(31, 20), objects_only)
	check("基準点が地図内でも足跡がはみ出す家は置かない", ed.map.objects.size(), 0)
	var prior_count: int = ed.history.undo_count()
	ed.paste_at(DST, objects_only)
	check("四マスとも空いた場所には家を一軒置く", [ed.map.objects.size(), object_at("house", DST).is_empty()], [1, false])
	if ed.history.undo_count() > prior_count:
		ed.undo()
	ed.switch_tab(source_tab)
	ed.clipboard.copy(ed.map, SRC)
	ed.switch_tab(other_tab)


func test_preview_input() -> void:
	# 関数試験に失敗しても、画面操作の試験は独立した貼り先から始める。
	other_tab = ed.new_tab(32, 24)
	prepare_destination()
	ed.set_mode("height")
	ed.set_view_mode("top")
	ed.look_at_cell(Vector2(DST) + Vector2(0.5, 0.5))
	ed.camera.force_update_scroll()
	await settle()
	var pixel := pixel_at(DST)
	await pointer(pixel)
	var before: Dictionary = ed.map.to_dict().duplicate(true)
	await keypress(KEY_V,true)
	var l: Dictionary = ed.layer_stack.layers.back()
	check("貼り付けは新規レイヤーで移動を開始",[ed.mode,ed._height_ui.selected_id,l.name,l.size],["height","move","貼り付け",SRC.size])
	check("レイヤーの内容はコピー元の高さと同じ",Array(l.heights),[10.0,30.0,50.0,70.0,90.0,110.0])
	ed.undo()
	check("貼り付けを一手で取り消す",ed.map.to_dict(),before)


# 家の足跡と表示位置を別々に照合する。四回転は一回ずつ実際に合成する。
func test_house_footprint() -> void:
	var origin := Vector2i(12, 6)
	ed.new_tab(24, 16)
	ed.begin_edit()
	check("四マスの家をコピー元に用意", ed.place_object("house", origin), true)
	var house := object_at("house", origin)
	house["dx"] = 0.25
	house["dy"] = -0.5
	ed.end_edit("家の準備")
	ed.clipboard.copy(ed.map, Rect2i(origin, Vector2i(2, 2)))
	var original = ed.clipboard
	var four_turns = original
	for i in 4:
		four_turns = four_turns.rotated(1)
	ed.new_tab(24, 16)
	var objects_only := {"terrain": false, "height": false, "edge": false, "objects": true}
	for row in [
		["右回転", original.rotated(1), Vector2i(2, 2), Vector2(0.5, 0.25)],
		["左右反転", original.flipped(true, false), Vector2i(6, 2), Vector2(-0.25, -0.5)],
		["上下反転", original.flipped(false, true), Vector2i(10, 2), Vector2(0.25, 0.5)],
		["四回転", four_turns, origin, Vector2(0.25, -0.5)],
	]:
		var label: String = row[0]
		var target: Vector2i = row[2]
		ed.clipboard = row[1]
		check(label + "した家は貼り付けで四マスを占める", ed.paste_at(target, objects_only), 4)
		var placed := object_at("house", target)
		check(label + "した家は貼り先の左上を基準に残る", placed.is_empty(), false)
		if placed.is_empty():
			continue
		var cells: Array[Vector2i] = ed.map.object_cells(placed)
		check(label + "した家の占有数", cells.size(), 4)
		for offset: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			check(label + "した家が貼り先の " + str(offset) + " を占める", cells.has(target + offset), true)
		check(label + "した家の表示位置のずれ", Vector2(placed.dx, placed.dy), row[3])
