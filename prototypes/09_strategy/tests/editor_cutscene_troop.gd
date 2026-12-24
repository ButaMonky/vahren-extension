# #629：部隊の帯の設定欄、下見、本番の画面。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Geometry := preload("res://scripts/strategy/cutscene_object_geometry.gd")
const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func scene(troop: Variant = null, extra := {}) -> Dictionary:
	var track := {"id": "p1", "kind": "portrait", "start": 0.0, "end": 4.0, "source": SAMPLE,
		"properties": {"clip": "idle", "x": 960.0, "y": 600.0, "scale": 2.0}}
	track.properties.merge(extra, true)
	if troop != null:
		track.troop = troop
	return {"duration": 4.0, "tracks": [track], "markers": []}


func crowd(count: int, columns: int) -> Dictionary:
	return {"count": count, "columns": columns, "gap_x": 48, "gap_y": 24, "stand": "idle", "move": "walk", "auto_face": true}


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var first := scene()
	first.erase("markers")
	board.edit_shot(first)
	await process_frame
	await pick_track(board)
	var enabled := node(board, "PortraitTroopEnabled") as CheckBox
	check(enabled != null and not node(board, "PortraitTroopFields").visible, "チェックがあり、初めは欄が隠れる")
	check(not board.shot.tracks[0].has("troop"), "初期値は書き込まない")
	enabled.button_pressed = true
	await process_frame
	check(board.shot.tracks[0].get("troop") == crowd(12, 4) and node(board, "PortraitTroopFields").visible, "チェックで12人4列")
	check(board._canvas._pose.portraits[0].troop.members.size() == 12, "下見に12人")
	board.undo_edit()
	await process_frame
	check(not board.shot.tracks[0].has("troop"), "元に戻す1回で消える")
	board.redo_edit()
	await process_frame
	await pick_track(board)
	(node(board, "PortraitTroop_count") as SpinBox).value = 8
	await process_frame
	check(int(board.shot.tracks[0].troop.count) == 8 and board._canvas._pose.portraits[0].troop.members.size() == 8, "人数を変える")
	board.undo_edit()
	await process_frame
	check(int(board.shot.tracks[0].troop.count) == 12, "人数も元に戻る")
	await pick_track(board)
	check((node(board, "PortraitTroopNote") as Label).text.contains("X・Y のキーがない"), "歩かない理由が出る")
	await RenderingServer.frame_post_draw
	var scroll := node(board, "PortraitTroopNote").get_parent()
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll != null:
		(scroll as ScrollContainer).ensure_control_visible(node(board, "PortraitTroopNote"))
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://") + "../../docs/codex/reports/2026-12-24_ISSUE-629-editor.png")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(board.shot))
	board.edit_shot(saved)
	await process_frame
	await pick_track(board)
	check((node(board, "PortraitTroopEnabled") as CheckBox).button_pressed
		and (node(board, "PortraitTroop_columns") as SpinBox).value == 4.0, "保存して読み直すと戻る")
	var box: Dictionary = Geometry._portrait(board._canvas, board._canvas._pose.portraits[0])
	var preview_troop: Dictionary = board._canvas._pose.portraits[0].troop
	var still := scene()
	still.tracks[0].source = "res://assets/blue_noise_64.png"
	still.tracks[0].troop = crowd(4, 2)
	still.erase("markers")
	board.edit_shot(still)
	await process_frame
	await pick_track(board)
	var stand := node(board, "PortraitTroop_stand") as OptionButton
	check(stand.disabled and (node(board, "PortraitTroop_move") as OptionButton).disabled
		and stand.tooltip_text.contains("骨の動きがない"), "骨の無い絵は動きの欄が止まる")
	var picture: Dictionary = Geometry._portrait(board._canvas, board._canvas._pose.portraits[0])
	check(picture.quad[2] - picture.quad[0] != Vector2.ZERO
		and board._canvas._object_rect(board._canvas._pose.portraits[0]).size == Vector2(112, 88), "一枚絵の枠も全員を囲む")
	board.free()
	await process_frame

	var plain := await play(scene())
	var one := await play(scene(crowd(1, 4)))
	check(one.image.get_data() == plain.image.get_data(), "1人の部隊は立ち絵と同じ絵")
	var twelve := await play(scene(crowd(12, 4)))
	check(twelve.image.get_data() != plain.image.get_data(), "12人は違う絵")
	check(twelve.troop == preview_troop, "下見と本番で同じ並び")
	twelve.image.save_png(ProjectSettings.globalize_path("res://") + "../../docs/codex/reports/2026-12-24_ISSUE-629-play.png")
	var faded := await play(scene(crowd(12, 4), {"opacity": 0.4}))
	check(faded.image.get_data() != twelve.image.get_data(), "透明度が効く")

	# 64人の縁：縁の色の出る範囲が部隊全体になり、選択枠に収まる。
	var outlined := await play(scene(crowd(64, 8), {"figure_outline_size": 6.0, "figure_outline_color": "#ff00ffff"}))
	var lone := await play(scene(crowd(1, 1), {"figure_outline_size": 6.0, "figure_outline_color": "#ff00ffff"}))
	var wide := marked(outlined.image)
	var small := marked(lone.image)
	check(wide.size.x > small.size.x + 500 and wide.size.y > small.size.y + 250, "縁が全員に付く：%s %s" % [wide, small])
	check(outlined.box.grow(10.0).encloses(wide), "64人の選択枠が全員を囲む：%s %s" % [outlined.box, wide])

	# 歩いている本番の画面で、途中の絵が足踏みと移動で変わる。
	var moving := scene(crowd(12, 4))
	moving.tracks[0].keys = {"x": [[0.0, 600.0], [3.0, 1200.0]]}
	var early := await play(moving, 0.5)
	var late := await play(moving, 1.0)
	check(early.troop.moving and early.troop.clip == "walk" and early.image.get_data() != late.image.get_data(), "本番で歩く")
	print("部隊の帯の画面　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func marked(image: Image) -> Rect2:
	var result := Rect2()
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var color := image.get_pixel(x, y)
			if color.r > 0.9 and color.b > 0.9 and color.g < 0.1:
				if result == Rect2():
					result = Rect2(x, y, 1, 1)
				result = result.expand(Vector2(x, y))
	return result


func play(shot: Dictionary, wait := 0.5) -> Dictionary:
	var doc := {"id": "troop", "name": "試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "部隊", "next": "end", "shot": shot},
		{"id": "end", "kind": "end", "text": "終わり"}]}
	var player := Player.new()
	root.add_child(player)
	check(player.begin(doc, {}), "本番を開く")
	player.set_process(false)
	player._process(wait)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var canvas: Control = player._canvas
	var frame: Dictionary = canvas._pose.portraits[0]
	var art: Dictionary = Geometry._portrait(canvas, frame)
	var place: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view() \
		* canvas._portrait_pose_transform(frame.pose, canvas._camera_for(frame))
	var box := Rect2(place * art.quad[0], Vector2.ZERO)
	for point: Vector2 in art.quad:
		box = box.expand(place * point)
	var result := {"image": root.get_texture().get_image(), "box": box, "troop": frame.get("troop", {})}
	player.free()
	await process_frame
	return result


# 立ち絵の枠と同じ「素材と時間」の中に欄があるので、開いてから調べる。
func pick_track(board: Control) -> void:
	board.select_track(0)
	await process_frame
	board._settings_open = true
	board._rebuild()
	await process_frame


func node(board: Control, title: String) -> Node:
	return board._fields.find_child(title, true, false)


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
