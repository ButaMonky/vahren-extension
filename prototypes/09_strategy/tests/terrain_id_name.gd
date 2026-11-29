# 作者の一時ライブラリに新しい地形を作り、名前の変更とIDの変更を別々に操作する。
# 地図・レイヤー・パレット・台本を実際に保存し、確認窓の取り消しと確定を比較する。
extends "res://tests/editor_terrain_palette.gd"

const Store := preload("res://scripts/terrain_world.gd")
const CELL := Vector2i(3,4)
var original_id := ""
var game_path := ""
var work_path := ""
var palette_path := ""
var maker


# ユーザーが文字を入力したときと同じ通知を出す。
func enter(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)


func maker_tab() -> void:
	var tabs = ed._mode_tabs
	await tap(tabs.get_global_transform_with_canvas() * tabs.get_tab_rect(6).get_center())


func read_files() -> Array:
	var contents := []
	for path in [game_path,work_path,palette_path]:
		contents.append(FileAccess.get_file_as_bytes(path))
	return contents


# 共有台本の文字列を一括置換せず、対象世界で地形を表す引数だけを読み替える。
func shared_script_aliases() -> void:
	var shared := {"path":{"name":"old","tracks":[{"type":"flood","terrain":"old"},{"type":"terrain","cells":[[7,8,2,"old"]]}]}}
	var changed: Array = ed.DataLoader.load_gimmicks(["path"],shared,{"old":"new"})
	var source: Array = ed.DataLoader.load_gimmicks(["path"],shared)
	check("共有台本の読み替えは地形だけ", changed[0].name == "old" and changed[0].tracks[0].terrain == "new" and changed[0].tracks[1].cells[0][3] == "new")
	check("別の世界の共有台本を維持", source[0] == shared.path and shared.path.tracks[0].terrain == "old")


# 容量の大きい作業ファイルも通常の保存形式で照合する。
func compressed_refs() -> void:
	var refs = preload("res://scripts/editor/terrain_id_refs.gd")
	var archive = preload("res://scripts/editor/work_archive.gd")
	var packed: Dictionary = archive.pack({"layers":[{"size":[2,2],"terrain":{"fill":"before"},"cover":[[2,"before"]],"side":[[3,"before"]]}]})
	var result: Dictionary = refs.rewrite_map({"editor_layers":packed,"terrain_palette":{"b":"before"},"terrain":["bb","bb"]},"before","after")
	var row: Dictionary = archive.unpack(result.data.editor_layers).layers[0]
	check("圧縮した地面・覆い・崖の面も置換", row.terrain.get("fill") == "after" and row.cover == [[2,"after"]] and row.side == [[3,"after"]] and result.data.editor_layers.codec == packed.codec)
	check("数えただけの元レイヤーは不変", archive.unpack(packed).layers[0].terrain.get("fill") == "before")


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920,1080)
	root.borderless = true
	root.gui_embed_subwindows = true
	temp_dir = OS.get_temp_dir().path_join("terrain-names-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	game_path = temp_dir.path_join("湖.json")
	work_path = temp_dir.path_join("湖.work.json")
	ed = BattleProbe.new()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.files.recent_path = temp_dir.path_join("recent.json")
	ed.files.backup_dir = temp_dir.path_join("backups")
	ed._height_ui.settings.storage_path = temp_dir.path_join("settings.json")
	root.add_child(ed)
	await settle()
	await fresh_map()
	shared_script_aliases()
	compressed_refs()
	ed.set_mode("terrain")
	await maker_tab()
	maker = ed.terrain_maker
	var field: LineEdit = maker.form.id_field
	var title_field: LineEdit = maker.form.title_field
	maker.new_terrain()
	enter(title_field,"湖のほとり")
	check("日本語名にも有効なIDを自動で作る", Store.valid_id(field.text) and not field.is_visible_in_tree())
	check("新規地形を保存", maker.save_current())
	original_id = maker.selected_id
	maker.new_terrain()
	enter(title_field,"湖のほとり")
	check("同じ名前なら番号を付けて区別する", field.text != original_id and field.text.begins_with(original_id) and field.text.right(1).is_valid_int())
	check("重複した表示名も保存できる", maker.save_current())
	maker.select_terrain(original_id)
	ed.set_mode("terrain")
	ed._height_ui.palette.add(original_id)
	ed._height_ui.palette.flush_selection()
	palette_path = ed.terrain_library_root.path_join("共通/terrain_palettes.json")
	ed.layer_stack.add(ed)
	ed.begin_edit()
	ed.set_cell(CELL,original_id,17,-1)
	ed.end_edit()
	ed.map.gimmicks.append("gimmicks/名前変更の確認.json")
	ed.gimmick_docs.append({"path":"gimmicks/名前変更の確認.json","data":{"format":"vahren-gimmick","version":1,"duration":3,"name":original_id,"tracks":[{"type":"flood","terrain":original_id},{"type":"terrain","cells":[[3,4,1,original_id]]}]}})
	check("作業用とゲーム用を保存", ed._save(work_path) and ed._export_map(game_path))
	var saved := read_files()
	await maker_tab()
	maker.select_terrain(original_id)
	enter(title_field,"春の浅瀬")
	check("表示名を変えてもIDを保つ", maker.save_current() and maker.selected_id == original_id)
	check("表示名だけでは地図・作業ファイルを書き換えない", read_files().slice(0,2) == saved.slice(0,2))
	ed._read_tab(work_path,false)
	ed.set_mode("terrain")
	var chip = ed._height_ui.palette_view.find_child("PaletteTile_"+original_id,true,false)
	check("保存済みの地形は同じIDで開き、パレットは新しい名前", ed.map.terrain[ed.map.idx(CELL)] == original_id and chip != null and "春の浅瀬" in chip.get_tooltip())
	ed.split_view.set_enabled(true)
	await maker_tab()
	maker.select_terrain(original_id)
	await advanced()
	enter(field,"spring_shore")
	await tap(maker._save.get_global_rect().get_center())
	var dialog = rename_dialog()
	if dialog != null:
		check("使っている場所の内訳と件数を表示", "地図" in dialog.dialog_text and "パレット" in dialog.dialog_text and "台本" in dialog.dialog_text and "全部書き換える" == dialog.ok_button_text)
		var original_files := read_files()
		await click_in_popup(dialog.get_cancel_button())
		check("やめるとファイル・編集中の地図がそのまま", read_files() == original_files and ed.map.terrain[ed.map.idx(CELL)] == original_id)
		var racing: Dictionary = preload("res://scripts/editor/terrain_rename.gd").plan(ed,maker.world,original_id,"spring_shore",maker.draft)
		var text := FileAccess.get_file_as_string(game_path)
		ed.files.write_text(game_path,text+"\n")
		var race_error: String = preload("res://scripts/editor/terrain_rename.gd").apply(ed,racing)
		check("確認中に別の保存があれば一部だけ書き換えない", not race_error.is_empty() and FileAccess.get_file_as_string(game_path) == text+"\n" and read_files().slice(1) == original_files.slice(1) and ed.map.terrain[ed.map.idx(CELL)] == original_id)
		enter(field,"spring_shore")
		await tap(maker._save.get_global_rect().get_center())
		dialog = rename_dialog()
		if dialog:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://task-109-rename.png")
			await click_in_popup(dialog.get_ok_button())
			await settle()
			var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(game_path))
			var work: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work_path))
			var groups: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(palette_path))
			check("新IDで定義を開き、旧IDを残さない", maker.selected_id == "spring_shore" and ed.map.terrain_defs.has("spring_shore") and not ed.map.terrain_defs.has(original_id))
			check("ゲーム用・作業用のパレットを新IDにする", "spring_shore" in disk.terrain_palette.values() and not original_id in disk.terrain_palette.values() and "spring_shore" in work.terrain_palette.values())
			var track: Dictionary = disk.get("gimmick_scripts",{}).get("gimmicks/名前変更の確認.json",{})
			check("台本の地形だけ置き換え、台本名はそのまま", track.get("name") == original_id and track.tracks[0].terrain == "spring_shore" and track.tracks[1].cells[0][3] == "spring_shore")
			check("世界のパレットと編集中のマスを更新", "spring_shore" in groups.groups["基本"] and not original_id in groups.groups["基本"] and ed.map.terrain[ed.map.idx(CELL)] == "spring_shore")
			# 改名前に持ち出したバックアップは、新IDで開いても元のバイト列を保つ。
			var detached := temp_dir.path_join("別保存の地図.work.json")
			var f := FileAccess.open(detached,FileAccess.WRITE)
			f.store_buffer(saved[1])
			f.close()
			ed._read_tab(detached,false)
			check("後から持ち込んだ旧地図とレイヤーを新IDで表示", ed.map.terrain[ed.map.idx(CELL)] == "spring_shore" and "spring_shore" in ed.layer_stack.layers[1].terrain and FileAccess.get_file_as_bytes(detached) == saved[1])
			ed._read_tab(work_path,false)
			check("作業ファイルを開き直してレイヤーと高さを復元", ed.map.terrain[ed.map.idx(CELL)] == "spring_shore" and ed.map.h_at(CELL) == 17 and "spring_shore" in ed.layer_stack.layers[1].terrain)
		else: check("再度確認を開ける",false)
	else: check("ID変更の確認が開く",false)
	ed.queue_free()
	await settle()
	print("地形のIDと表示名：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng > 0))


func advanced() -> void:
	var toggle: BaseButton = maker.find_child("TerrainMakerAdvanced",true,false)
	if toggle and not maker.form.id_field.is_visible_in_tree():
		await tap(toggle.get_global_rect().get_center())
	check("詳しい設定でIDを編集できる",maker.form.id_field.is_visible_in_tree() and maker.form.id_field.editable)


func rename_dialog() -> ConfirmationDialog:
	for dialog in maker.find_children("*","ConfirmationDialog",true,false):
		if dialog.visible and dialog.ok_button_text == "全部書き換える": return dialog
	return null
