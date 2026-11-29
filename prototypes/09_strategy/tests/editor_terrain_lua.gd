# 入力した地形Luaを一時の世界に保存し、エディターを作り直して試験戦闘のログを読む。
extends SceneTree

const Maps := preload("res://scripts/battle_map.gd")
const Store := preload("res://scripts/terrain_world.gd")
const Library := preload("res://scripts/library.gd")

# ふつうの試験戦闘と同じ実行ファイル・シーン・地図引数で起動し、自動で閉じてゲームのUTF-8ログを読む。
class PreviewEditor extends "res://scripts/editor/editor_main.gd":
	var battle_output := ""
	var exit_status := -1
	func _launch_test_battle(args: PackedStringArray) -> int:
		var log_path := OS.get_temp_dir().path_join("terrain-lua-%s.log" % Crypto.new().generate_random_bytes(8).hex_encode())
		var options := PackedStringArray(["--log-file",log_path,"--quit-after","15","--windowed","--resolution","800x600","--rendering-driver","opengl3"])
		options.append_array(args)
		exit_status = OS.execute(OS.get_executable_path(),options)
		if FileAccess.file_exists(log_path):
			battle_output = FileAccess.get_file_as_string(log_path)
			DirAccess.remove_absolute(log_path)
		return 0 if exit_status == 0 else -1

var ok := 0
var ng := 0

func check(label: String, passed: bool) -> void:
	if passed: ok += 1
	else: ng += 1
	print("OK " if passed else "NG ",label)


func settle() -> void:
	for i in 3: await process_frame


# 画面上のボタンへ実際の押下・解放を届ける。
func click(button: Button) -> void:
	var pos := button.get_global_rect().get_center()
	root.warp_mouse(pos)
	await settle()
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = pos
		event.global_position = pos
		root.push_input(event,true)
	await settle()


func start_editor(raw: Dictionary) -> PreviewEditor:
	var ed := PreviewEditor.new()
	root.add_child(ed)
	await settle()
	ed.replace_map(raw,false)
	ed.set_mode("terrain_maker")
	await settle()
	return ed


func _initialize() -> void:
	await settle()
	root.size = Vector2i(1920,1080)
	var world := "lua-test-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var raw := Maps.blank_dict(32,24)
	raw.world = world
	raw.terrain_palette = {"g":"grass","d":"dirt","r":"rock"}
	for y in 24: raw.terrain[y] = "g".repeat(12) + "d".repeat(19) + "r"
	# 雪は覆いだけ、岩場は繰り返しあっても台本なし。砂は地図に出ない。
	raw.cover = [[0,"snow"],[1,"snow"]]
	var ed := await start_editor(raw)
	var maker = ed.terrain_maker
	maker._load_world(world,"grass")
	var script_text := 'local total = 0\nfor i=1,3 do total=total+i end\nlog(terrain_id .. "=" .. total)'
	for id in ["grass","dirt","snow","sand"]:
		maker.select_terrain(id)
		var input: CodeEdit = maker.form.lua_source
		input.text = script_text
		input.text_changed.emit()
		await click(maker._save)
		check("地形に保存 " + id, Store.resolve(ed.common_terrain_defs,world).get(id,{}).get("battle_start_lua") == script_text)
	maker.select_terrain("grass")
	maker.form.lua_source.text = "local a=1\nif then end"
	maker.form.lua_source.text_changed.emit()
	await click(maker._save)
	check("保存時の構文エラーに地形と行番号を表示", maker._message.text.contains("grass:2:") and Store.resolve(ed.common_terrain_defs,world).grass.battle_start_lua == script_text)
	ed.queue_free()
	await settle()
	ed = await start_editor(raw)
	maker = ed.terrain_maker
	maker._load_world(world,"grass")
	check("新しいエディターで本文と改行が復元される",maker.form.lua_source.text == script_text)
	(maker.form.get_parent() as ScrollContainer).ensure_control_visible(maker.form.lua_source)
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://terrain-lua-maker.png")
	ed.set_mode("terrain")
	await settle()
	for button: Button in ed.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and button.text == "試験戦闘":
			await click(button)
			break
	check("試験戦闘の子プロセスが正常終了", ed.exit_status == 0 and not ed.battle_output.contains("ERROR:"))
	for id in ["grass","dirt","snow"]:
		var marker := "[地形Lua:%s] %s=6" % [id,id]
		check(marker, ed.battle_output.count(marker) == 1)
	check("空欄の岩場と未配置の砂は実行しない",ed.battle_output.count("[地形Lua:")==3)
	if ng: print(ed.battle_output)
	ed.queue_free()
	await settle()
	var dir := Library.ROOT.path_join(world)
	DirAccess.remove_absolute(dir.path_join(Store.FILE))
	DirAccess.remove_absolute(dir)
	print("地形Luaの試験：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng>0))
