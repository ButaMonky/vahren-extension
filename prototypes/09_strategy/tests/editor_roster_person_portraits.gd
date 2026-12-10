# 通常の戦略の拠点と人材一覧で、顔の絵と既存の部隊チップを画素で照合する。
extends "res://tests/editor_blank_project_campaign.gd"

const Faces := preload("res://tests/cutscene_person_cast_fixture.gd")
const SLOT := 36
const GAP := 4
const STRIDE := SLOT + GAP
const IDS := ["mio", "toki", "suzu", "ren"]


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_folder = ProjectSettings.globalize_path("user://roster-faces-%d" % Time.get_ticks_usec())
	var a := Faces.make_rig(_folder, 0)
	var b := Faces.make_rig(_folder, 1)
	if _check(not a.is_empty() and not b.is_empty(), "帽子の人と長髪の人の異なる立ち絵を用意"):
		await _roster_trial(a.get_base_dir().path_join("head.png"), b.get_base_dir().path_join("head.png"))
	_bridge.core = null
	_remove_tree(_folder)
	print("拠点と人材一覧の顔の絵　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _roster_trial(first: String, second: String) -> void:
	var sample: Dictionary = Loader.load_json("res://data/strategy/rebuilt_pass.json")
	sample.erase("intro_events")
	sample.events = []
	var faces := {"mio": {"default": first}, "toki": {"default": second},
		"suzu": {"微笑み": second}, "ren": {"default": _folder.path_join("欠けた顔.png")}}
	for p: Dictionary in sample.persons:
		p.merge({"base": "port", "faction": "ferrymen", "leader": "knight", "troop": "archer",
				"troops": 3, "portraits": faces[p.id]}, true)
	var game := await _title()
	game._workshop_scenario = sample
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "渡し守で通常の戦略を開始"): return
	await process_frame
	_click(game.overlay, game.base_pos("port"))
	await process_frame
	var list: ItemList = game.person_list
	if not _check(game.selected_base == "port" and list.item_count == 4,
			"港をクリックして4人の部隊を開く"): return
	var pair: Texture2D = game._unit_chips.pair(game.core.unit_defs, "knight", "archer", 0)
	var captain: Texture2D = game._unit_chips.texture(game.core.unit_defs, "knight", 0)
	var recruit: Texture2D = game._unit_chips.texture(game.core.unit_defs, "archer", 0)
	if not _check(pair != null and captain != null and recruit != null,
			"従来の青い騎兵隊長・弓兵の絵を読み込める"): return
	if not _check(captain.get_image().get_data() != recruit.get_image().get_data(), "隊長と配下は見分けられる二種類の絵"): return
	var base_icons := {}
	for id: String in IDS:
		var row := _row(list, id)
		if not _check(row >= 0, "拠点の行には人材IDがある " + id): return
		var icon := list.get_item_icon(row)
		base_icons[id] = icon
		if id in ["mio", "toki"]:
			_check(_composite(icon, pair, first if id == "mio" else second),
					"%s の拠点行は本人の顔・隊長・配下の順で既存の2枚を保つ" % id)
		else:
			_check(icon == pair, "%s の拠点行は基本の顔が使えず、従来の2枚をそのまま使用" % id)
	if not _check(_click_item(list, "toki"), "顔のあるトキの行をクリックして選択"): return
	game._refresh()
	await process_frame
	_check(list.is_selected(_row(list, "toki")) and game._selected_ids() == ["toki"],
			"一覧再表示後も選んだ人材を保つ")
	for id: String in IDS:
		_check(list.get_item_icon(_row(list, id)) == base_icons[id], id + " の再表示に同じテクスチャを再利用")
	if not _check(_press(game, "人材一覧"), "戦略画面から人材一覧を開く"): return
	await process_frame
	var tree := game.dialog.find_child("RosterTable", true, false) as Tree
	if not _check(tree != null and tree.is_visible_in_tree(), "画面に人材一覧の表を表示"): return
	var remaining := IDS.duplicate()
	var item := tree.get_root().get_first_child()
	while item != null:
		var id := str(item.get_metadata(0))
		if id in IDS:
			var icon := item.get_icon(0)
			if id in ["mio", "toki"]:
				_check(_composite(icon, captain, first if id == "mio" else second),
						id + " の人材名の欄に本人の顔と隊長を表示")
			else:
				_check(icon == captain, id + " の人材名の欄に従来の隊長を表示")
			_check(item.get_icon(4) == recruit, id + " の兵種の欄に従来の配下を表示")
			remaining.erase(id)
		item = item.get_next()
	_check(remaining.is_empty(), "人材一覧でも4人全員を照合")
	var path := OS.get_environment("VAHREN_ROSTER_PORTRAIT_CAPTURE")
	if not path.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(path) == OK, "実際の人材一覧の画面を保存")


func _row(list: ItemList, id: String) -> int:
	for index in list.item_count:
		if list.get_item_metadata(index) == id:
			return index
	return -1


# 元画像を36マス内に縮めた色と位置、4pxの間隔、その右の全画素を別々に照合する。
func _composite(texture: Texture2D, tail: Texture2D, original: String) -> bool:
	if texture == null or texture.get_width() != STRIDE + tail.get_width() or texture.get_height() != SLOT:
		return false
	var actual := texture.get_image()
	var expected := Image.load_from_file(original)
	# 見本の頭は72×60。半分にして36×30、上下に3pxの余白を取る。
	expected.resize(36, 30, Image.INTERPOLATE_NEAREST)
	var head := Image.create_empty(STRIDE, SLOT, false, Image.FORMAT_RGBA8)
	head.blit_rect(expected, Rect2i(0, 0, 36, 30), Vector2i(0, 3))
	var left := actual.get_region(Rect2i(0, 0, STRIDE, SLOT))
	var rest := actual.get_region(Rect2i(STRIDE, 0, tail.get_width(), SLOT))
	return left.get_data() == head.get_data() and rest.get_data() == tail.get_image().get_data()
