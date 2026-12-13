extends Node
const Archive:=preload("work_archive.gd")
const TerrainAssets := preload("res://scripts/terrain_map_assets.gd")
const ObjectLoops := preload("res://scripts/object_loop_assets.gd")
const GimmickSprites := preload("res://scripts/gimmick_sprite_assets.gd")
var ed
var directory:="user://autosave"
var marker:=""
var worker:Thread
var elapsed:=0.0
var pending:=false
var last_snapshot_ms:=0.0
var recovery:AcceptDialog
var previous_marks:Array[String]=[]

const TEST_ROOT := "user://autosave-test"
var isolated := false


# 試験（--script で起動）では、実行ごとに別の置き場所を使う。止めた試験の自動保存が、
# 次の試験やユーザーの起動で「復元できる作業」の窓を開かないようにする（#730）。
static func running_as_test() -> bool:
	return OS.get_cmdline_args().has("--script")


func setup(editor) -> void:
	ed=editor
	if running_as_test() and directory == "user://autosave":
		isolated = true
		_drop_finished_test_folders()
		directory = TEST_ROOT.path_join(str(OS.get_process_id()))
	var base:=ProjectSettings.globalize_path(directory)
	DirAccess.make_dir_recursive_absolute(base)
	for file in DirAccess.get_files_at(base):
		if file.begins_with("running-") and file.ends_with(".mark") and not OS.is_process_running(file.trim_prefix("running-").trim_suffix(".mark").to_int()):
			previous_marks.append(base.path_join(file))
	marker=base.path_join("running-%d.mark"%OS.get_process_id())
	var f:=FileAccess.open(marker,FileAccess.WRITE)
	if f:f.store_string(str(Time.get_unix_time_from_system()))
	if not previous_marks.is_empty():open_list.call_deferred(true)

func _exit_tree() -> void:
	if worker and worker.is_started():worker.wait_to_finish()
	if marker!="" and FileAccess.file_exists(marker):DirAccess.remove_absolute(marker)
	if isolated:
		_remove_folder(ProjectSettings.globalize_path(TEST_ROOT.path_join(str(OS.get_process_id()))))


const TEST_FOLDER_STALE_SECONDS := 6 * 3600


# 前に止めた試験の置き場所のうち、6時間以上さわられていない物を消す。
# 同時に動いている別の試験の置き場所は消さない（ほかの実行が動いているかは確かめられないため時刻で見る）。
func _drop_finished_test_folders() -> void:
	var root := ProjectSettings.globalize_path(TEST_ROOT)
	if not DirAccess.dir_exists_absolute(root):
		return
	var now := int(Time.get_unix_time_from_system())
	for name in DirAccess.get_directories_at(root):
		if not name.is_valid_int() or int(name) == OS.get_process_id():
			continue
		var folder := root.path_join(name)
		var newest := 0
		for file in DirAccess.get_files_at(folder):
			newest = maxi(newest, int(FileAccess.get_modified_time(folder.path_join(file))))
		if now - newest >= TEST_FOLDER_STALE_SECONDS:
			_remove_folder(folder)


static func _remove_folder(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for child in DirAccess.get_directories_at(path):
		_remove_folder(path.path_join(child))
	DirAccess.remove_absolute(path)

func busy() -> bool:
	if ed.has_node("TerrainNoiseScatter"): return true
	return ed._painting or ed.paint_input.drawing or ed.more_paint.dragging or ed.footprint.painting or ed.edge_slope.dragging or ed.layer_ops.dragging or ed.transform_tools.dragging or ed._section.is_dragging() or ed.path_tool.drag!="" or ed.selection_extras.before!=null

func _process(delta:float) -> void:
	if not ed or not ed.is_node_ready():return
	if worker and not worker.is_alive():
		var success=worker.wait_to_finish()
		if not success:ed._message("自動保存できませんでした")
		worker=null
	if not ed._height_ui.settings.autosave_enabled:return
	elapsed+=delta
	if elapsed>=ed._height_ui.settings.autosave_minutes*60:
		elapsed=0
		pending=true
	if pending and not worker and not busy():capture()

func capture() -> void:
	if worker or busy():pending=true;return
	pending=false
	var start:=Time.get_ticks_usec()
	var snapshots:Array=[]
	ed._height_ui.palette.flush_selection()
	for i in ed.docs.size():
		var doc=ed.docs[i]
		var live:bool=i==ed.doc_i
		if not (ed.dirty if live else doc.dirty):continue
		var model=Archive.map_snapshot(ed.map) if live else doc.map_snapshot
		var scripts: Array = ed.gimmick_docs if live else doc.gimmick_docs
		var originals: Dictionary = ed._original_docs if live else doc.original_docs
		var edits := {}
		for script in scripts:
			if originals.get(script.path) != script.data:
				edits[script.path] = script.data.duplicate(true)
		var stack=Archive.stack_snapshot(ed.layer_stack,model) if live else Archive.stack_snapshot(doc.layer_stack)
		var palette_group: String = ed._height_ui.palette.active_group if live else doc.palette_group
		var source: String = ed.current_path if live else String(doc.path)
		var colors:={}
		if ed.map:
			for terrain_id in ed.map.terrain_defs:colors[terrain_id]=Color(String(ed.map.terrain_defs[terrain_id].get("color","#808080")))
		snapshots.append({"id":doc.autosave_id,"source":source,"colors":colors,"model":model,"gimmick_edits":edits,"stack":stack,"palette_group":palette_group,"guides":doc.guides.duplicate(true),"paths":doc.paths.duplicate(true),"channels":doc.channels.duplicate(true)})
	last_snapshot_ms=(Time.get_ticks_usec()-start)/1000.0
	if snapshots.is_empty():return
	var path:=ProjectSettings.globalize_path(directory)
	var keep:int=ed._height_ui.settings.autosave_keep
	worker=Thread.new()
	if worker.start(_write.bind(snapshots,path,keep))!=OK:
		worker=null;ed._message("自動保存を開始できませんでした")

func _write(batch: Array,path: String,keep: int) -> bool:
	for snap in batch:
		var model:Dictionary=snap.model if snap.model is Dictionary else snap.model.to_dict()
		if not snap.gimmick_edits.is_empty():
			var scripts: Dictionary = model.get("gimmick_scripts", {})
			scripts.merge(snap.gimmick_edits, true)
			model.gimmick_scripts = scripts
		model.editor_palette_group = snap.palette_group
		var size:=Vector2i(model.size[0],model.size[1])
		for row in snap.stack.layers:
			if row.terrain.is_empty():
				var ids: Array[String]=[]
				ids.resize(row.size.x*row.size.y)
				ids.fill("")
				row.terrain=ids
		var layers:Dictionary=snap.stack.export_layers()
		model.editor_layers=Archive.pack(layers) if size.x*size.y>=65536 else layers
		for key in ["guides","paths","channels"]:
			if not snap[key].is_empty():model["editor_"+key]=snap[key]
		var stem: String=snap.id+"-"+str(int(Time.get_unix_time_from_system()*1000))+"-"+str(Time.get_ticks_usec())
		var dest:=path.path_join(stem+".work.json")
		if ObjectLoops.has_references(model) and not ObjectLoops.preserve_existing(model, dest).is_empty():
			return false
		# 同梱画像を先に置き、画像を書けなかった自動保存は復元一覧に出さない。
		# 復元後は地図の保存先が空になるので、各トラックに記録した画像の起点を使う。
		# 既に欠けた画像は参照を残し、従来どおり復元時の検査で知らせる。
		var sprites := GimmickSprites.plan_map(model, "", false, true)
		var terrain := TerrainAssets.plan_map(model, "", false, true)
		sprites.sheets.merge(terrain.sheets)
		sprites.sheets.merge(preload("res://scripts/map_backdrop.gd").plan_map(model).sheets)
		if not String(sprites.problem).is_empty() or not String(terrain.problem).is_empty() \
				or not GimmickSprites.write_sheets(sprites.sheets, dest).is_empty():
			return false
		var temp := dest + ".tmp"
		var f := FileAccess.open(temp, FileAccess.WRITE)
		if not f:
			return false
		var content := JSON.stringify(model, "", false, true)
		var written := f.store_string(content)
		f.flush()
		written = written and f.get_error() == OK
		f.close()
		var metadata := path.path_join(stem + ".meta")
		if not written or not _write_metadata(metadata, {
			"name": model.name, "source": String(snap.get("source", "")),
			"size": [size.x, size.y], "sha256": content.sha256_text(),
		}) or DirAccess.rename_absolute(temp, dest) != OK:
			DirAccess.remove_absolute(temp)
			if FileAccess.file_exists(metadata):
				DirAccess.remove_absolute(metadata)
			return false
		thumbnail(model, size, snap.get("colors", {})).save_png(path.path_join(stem + ".png"))
		var group := _history_key(dest, String(snap.get("source", "")), false)
		var versions: Array = _histories(path).get(group, [])
		if versions.size() > maxi(1, keep) and versions[0].path == dest:
			for i in range(maxi(1, keep), versions.size()):
				# 同時刻に別のタブが保存したときは、新旧を断定して捨てない。
				if versions[i].time < versions[maxi(1, keep) - 1].time:
					discard(versions[i].path)
	return true

# 台帳を先に確定し、復元一覧へは作業JSONの正式名が見えた時点で出す。
static func _write_metadata(path: String, data: Dictionary) -> bool:
	var temp := path + ".tmp"
	var out := FileAccess.open(temp, FileAccess.WRITE)
	if out == null:
		return false
	var written := out.store_string(JSON.stringify(data))
	out.flush()
	written = written and out.get_error() == OK
	out.close()
	if written and DirAccess.rename_absolute(temp, path) == OK:
		return true
	DirAccess.remove_absolute(temp)
	return false


# 一覧の小さな絵。地形の色（地図での色）を、高さで明暗をつけて描く。
# 高さは低い所から高い所までに広げる（平らな地図でも真っ黒にしない）。地形の色がなければ緑の濃淡。
static func thumbnail(model: Dictionary, size: Vector2i, colors: Dictionary = {}) -> Image:
	var img:=Image.create_empty(56,40,false,Image.FORMAT_RGB8)
	var low:=255
	var high:=0
	var samples:=[]
	for y in 40:
		var row:String=model.height[mini(size.y-1,y*size.y/40)]
		var line:=[]
		for x in 56:
			var v:=row.substr(2*mini(size.x-1,x*size.x/56),2).hex_to_int()
			low=mini(low,v);high=maxi(high,v)
			line.append(v)
		samples.append(line)
	var palette:Dictionary=model.get("terrain_palette",{})
	var rows:Array=model.get("terrain",[])
	for y in 40:
		var cy:=mini(size.y-1,y*size.y/40)
		for x in 56:
			var k:=0.5 if high==low else float(samples[y][x]-low)/float(high-low)
			var cx:=mini(size.x-1,x*size.x/56)
			var base:=Color(-1,0,0)
			if not colors.is_empty() and cy<rows.size() and cx<String(rows[cy]).length():
				var terrain_id:=String(palette.get(String(rows[cy])[cx],""))
				if colors.has(terrain_id):base=colors[terrain_id]
			if base.r<0:
				img.set_pixel(x,y,Color(0.24,0.36,0.24).lerp(Color(0.82,0.86,0.7),k))
			else:
				img.set_pixel(x,y,base.darkened(0.35*(1.0-k)) if k<1.0 else base)
	return img


# 一覧に出す情報。古い形式（名前だけの .meta）も読む。
static func describe(file: String) -> Dictionary:
	var stem:=file.trim_suffix(".work.json")
	# legacy＝元のファイルを記録していなかった古い形式（名前だけ、または記録なし）。
	var info:={"name":file.get_file(),"source":"","size":[],"legacy":true}
	if FileAccess.file_exists(stem+".meta"):
		var text:=FileAccess.get_file_as_string(stem+".meta")
		var json:=JSON.new()
		# 名前だけの古い形式を JSON として読まない（読むとエラーが出る）。
		if text.strip_edges().begins_with("{") and json.parse(text)==OK and json.data is Dictionary:
			info.merge(json.data,true)
			info.legacy = not json.data.get("source") is String
		elif not text.strip_edges().is_empty():
			info.name=text
	var saved_at:=FileAccess.get_modified_time(file)
	var source: String = info.source if info.source is String else ""
	info.source = source
	# 名前がなければ、元のファイル名で補う。
	var label: String = info.name.strip_edges() if info.name is String else ""
	if label.is_empty():
		label=source.get_file().get_basename() if not source.is_empty() else "名前のない地図"
	var parts:=[label]
	if not source.is_empty():
		parts.append("元：%s" % source.get_file())
	elif info.legacy:
		parts.append("元のファイル：記録なし（古い自動保存）")
	else:
		parts.append("まだ保存していない地図")
	if info.size is Array and info.size.size() == 2 and (info.size[0] is float or info.size[0] is int) \
			and (info.size[1] is float or info.size[1] is int):
		parts.append("%d×%d マス" % [int(info.size[0]),int(info.size[1])])
	parts.append(Time.get_datetime_string_from_unix_time(saved_at+int(Time.get_time_zone_from_system().bias)*60,true))
	var newer:=false
	if not source.is_empty():
		if not FileAccess.file_exists(source):
			parts.append("元のファイルが見つかりません")
		else:
			var original:=FileAccess.get_modified_time(source)
			newer=saved_at>original
			parts.append("保存した版より新しい" if newer else ("保存した版と同じ時刻" if saved_at==original else "保存した版より古い"))
	info.text="　".join(parts)
	if not source.is_empty():
		info.tooltip="元のファイル：%s" % source
	elif info.legacy:
		info.tooltip="古い形式の自動保存のため、元のファイルの場所は記録されていません"
	else:
		info.tooltip="一度も保存していない地図の自動保存です"
	info.newer=newer
	return info


func discard(file: String) -> bool:
	if FileAccess.file_exists(file) and DirAccess.remove_absolute(file) != OK:
		return false
	# 同じ同梱画像を読む他の自動保存や開いている復元タブがあるため、画像は残す。
	for extension: String in [".png", ".meta"]:
		var sidecar := file.trim_suffix(".work.json") + extension
		if FileAccess.file_exists(sidecar):
			DirAccess.remove_absolute(sidecar)
	return true


# 保存先が分かる地図はタブを開き直しても同じ履歴にする。元が不明な版は個別に残す。
static func _history_key(file: String, source: String, legacy: bool) -> String:
	if not legacy and not source.is_empty() and source.is_absolute_path():
		var normalized := ProjectSettings.globalize_path(source).replace("\\", "/").simplify_path()
		return "file:" + (normalized.to_lower() if OS.get_name() == "Windows" else normalized)
	var parts := file.get_file().trim_suffix(".work.json").rsplit("-", true, 2)
	if not legacy and source.is_empty() and parts.size() == 3 and parts[1].is_valid_int() and parts[2].is_valid_int():
		return "tab:" + parts[0]
	return "unknown:" + file


static func _histories(base: String) -> Dictionary:
	var newest_first: Array[Dictionary] = []
	for name in DirAccess.get_files_at(base):
		if not name.ends_with(".work.json"):
			continue
		var path := base.path_join(name)
		var info := describe(path)
		var parts := name.trim_suffix(".work.json").rsplit("-", true, 2)
		info.path = path
		info.time = parts[1].to_int() if parts.size() == 3 and parts[1].is_valid_int() else FileAccess.get_modified_time(path) * 1000
		info.sequence = parts[2].to_int() if parts.size() == 3 else 0
		info.group = _history_key(path, String(info.source), info.legacy)
		newest_first.append(info)
	newest_first.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.time != b.time:
			return a.time > b.time
		if a.path.get_file().get_slice("-", 0) == b.path.get_file().get_slice("-", 0) and a.sequence != b.sequence:
			return a.sequence > b.sequence
		return a.path < b.path)
	var grouped := {}
	for info: Dictionary in newest_first:
		if not grouped.has(info.group):
			grouped[info.group] = []
		grouped[info.group].append(info)
	return grouped


# 一括削除は、今回の方式で書き込んだ最新版が破損していない履歴に限る。
static func _older_to_discard(histories: Dictionary) -> Array[String]:
	var older: Array[String] = []
	for versions: Array in histories.values():
		if versions.size() < 2:
			continue
		var latest: Dictionary = versions[0]
		var hash: Variant = latest.get("sha256", "")
		if not hash is String or hash.is_empty() or FileAccess.get_sha256(latest.path) != hash:
			continue
		for i in range(1, versions.size()):
			if versions[i].time < latest.time:
				older.append(versions[i].path)
	return older


func _fill_recovery_list(list: ItemList, prune: Button, show_old: bool, base: String, preferred: String) -> void:
	list.clear()
	var has_older := false
	for versions: Array in _histories(base).values():
		has_older = has_older or versions.size() > 1
		for i in (versions.size() if show_old else 1):
			var info: Dictionary = versions[i]
			var preview: String = info.path.trim_suffix(".work.json") + ".png"
			var pic := Image.load_from_file(preview) if FileAccess.file_exists(preview) and not info.legacy else null
			var label: String = info.text
			if info.legacy:
				label += "　（古い版のため絵なし）"
			if i > 0:
				label = "　古い版　" + label
			elif versions.size() > 1:
				label += "　（古い版 %d件）" % (versions.size() - 1)
			var index := list.add_item(label, ImageTexture.create_from_image(pic) if pic and not pic.is_empty() else null)
			list.set_item_metadata(index, info.path)
			list.set_item_tooltip(index, info.tooltip)
			if info.path == preferred:
				list.select(index)
	if list.item_count > 0 and list.get_selected_items().is_empty():
		list.select(0)
	prune.disabled = not has_older


func _selected_recovery(list: ItemList) -> String:
	var selected := list.get_selected_items()
	return String(list.get_item_metadata(selected[0])) if not selected.is_empty() else ""


func open_list(after_crash := false) -> void:
	var base := ProjectSettings.globalize_path(directory)
	if after_crash and _histories(base).is_empty():
		acknowledge()
		return
	if is_instance_valid(recovery):
		recovery.popup_centered()
		return
	recovery = AcceptDialog.new()
	recovery.title = "復元できる作業があります" if after_crash else "自動保存から開く"
	recovery.get_ok_button().text = "後で"
	var box := VBoxContainer.new()
	recovery.add_child(box)
	var show_old := CheckButton.new()
	show_old.text = "古い版も表示"
	show_old.name = "RecoveryShowOlder"
	box.add_child(show_old)
	var list := ItemList.new()
	list.name = "RecoveryList"
	list.custom_minimum_size = Vector2(760, 260)
	list.fixed_icon_size = Vector2i(56, 40)
	box.add_child(list)
	var row := HBoxContainer.new()
	box.add_child(row)
	var restore: Button = ed._button("復元", func():
		var path := _selected_recovery(list)
		if not path.is_empty() and ed._read_tab(path, true) >= 0:
			acknowledge()
			recovery.hide())
	restore.tooltip_text = "名前のないタブとして開きます。保存するときに保存先を選びます。"
	row.add_child(restore)
	var confirm := ConfirmationDialog.new()
	confirm.name = "RecoveryDiscardConfirm"
	confirm.title = "自動保存を捨てる"
	confirm.ok_button_text = "捨てる"
	confirm.cancel_button_text = "やめる"
	recovery.add_child(confirm)
	var prune_confirm := ConfirmationDialog.new()
	prune_confirm.name = "RecoveryPruneConfirm"
	prune_confirm.title = "古い自動保存をまとめて捨てる"
	prune_confirm.ok_button_text = "捨てる"
	prune_confirm.cancel_button_text = "やめる"
	recovery.add_child(prune_confirm)
	row.add_child(ed._button("捨てる…", func():
		var path := _selected_recovery(list)
		if path.is_empty():
			return
		confirm.set_meta("path", path)
		confirm.dialog_text = "選んだ自動保存を1件捨てますか？\n%s\n捨てると元に戻せません。" % list.get_item_text(list.get_selected_items()[0])
		confirm.popup_centered()))
	var prune: Button = ed._button("古い自動保存をまとめて捨てる…", func():
		var older := _older_to_discard(_histories(base))
		if older.is_empty():
			ed._message("最新版を照合できる履歴に、捨てられる古い版がありません。")
			return
		prune_confirm.set_meta("paths", older)
		prune_confirm.dialog_text = "最新版を確認できた履歴の古い版を%d件捨てますか？\n捨てると元に戻せません。" % older.size()
		prune_confirm.popup_centered())
	prune.name = "RecoveryPrune"
	row.add_child(prune)
	var refresh := func() -> void:
		_fill_recovery_list(list, prune, show_old.button_pressed, base, _selected_recovery(list))
	show_old.toggled.connect(func(_enabled: bool) -> void: refresh.call())
	confirm.confirmed.connect(func():
		var path: String = confirm.get_meta("path", "")
		if not path.is_empty() and not discard(path):
			ed._message("選んだ自動保存を捨てられませんでした。")
		refresh.call()
		if list.item_count == 0:
			acknowledge()
			recovery.hide())
	prune_confirm.confirmed.connect(func():
		var approved: Array = prune_confirm.get_meta("paths", [])
		var deleted := 0
		for path: String in _older_to_discard(_histories(base)):
			if approved.has(path) and discard(path):
				deleted += 1
		if deleted < approved.size():
			ed._message("最新版を確認できなくなった履歴や、削除できなかった自動保存は残しました。")
		refresh.call())
	var later_note := Label.new()
	later_note.name = "RecoveryLaterNote"
	if after_crash:
		later_note.text = "「後で」か×で閉じると、次にエディターを開いたときにもう一度聞きます。"
	else:
		later_note.text = "「後で」か×で閉じても自動保存は残ります。もう一度開くときは「自動保存から開く」を使ってください。"
	later_note.add_theme_font_size_override("font_size", 13)
	later_note.modulate = Color(1, 1, 1, 0.7)
	box.add_child(later_note)
	ed._ui.add_child(recovery)
	recovery.visibility_changed.connect(func():
		if is_instance_valid(recovery) and not recovery.visible:
			recovery.queue_free())
	refresh.call()
	recovery.popup_centered()


func acknowledge() -> void:
	for file in previous_marks:
		if FileAccess.file_exists(file):DirAccess.remove_absolute(file)
	previous_marks.clear()
