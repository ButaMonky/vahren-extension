extends Node
const Archive:=preload("work_archive.gd")
const ObjectLoops := preload("res://scripts/object_loop_assets.gd")
var ed
var directory:="user://autosave"
var marker:=""
var worker:Thread
var elapsed:=0.0
var pending:=false
var last_snapshot_ms:=0.0
var recovery:AcceptDialog
var previous_marks:Array[String]=[]

func setup(editor) -> void:
	ed=editor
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
		if live:
			for script in ed.gimmick_docs:
				if not ed._original_docs.has(script.path) or ed._original_docs[script.path]!=script.data:model.gimmick_scripts[script.path]=script.data.duplicate(true)
		var stack=Archive.stack_snapshot(ed.layer_stack,model) if live else Archive.stack_snapshot(doc.layer_stack)
		var palette_group: String = ed._height_ui.palette.active_group if live else doc.palette_group
		var source: String = ed.current_path if live else String(doc.path)
		var colors:={}
		if ed.map:
			for terrain_id in ed.map.terrain_defs:colors[terrain_id]=Color(String(ed.map.terrain_defs[terrain_id].get("color","#808080")))
		snapshots.append({"id":doc.autosave_id,"source":source,"colors":colors,"model":model,"stack":stack,"palette_group":palette_group,"guides":doc.guides.duplicate(true),"paths":doc.paths.duplicate(true),"channels":doc.channels.duplicate(true)})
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
		var temp:=dest+".tmp"
		var f:=FileAccess.open(temp,FileAccess.WRITE)
		if not f:return false
		f.store_string(JSON.stringify(model,"",false,true));f.flush()
		var err:=f.get_error();f.close()
		if err!=OK or DirAccess.rename_absolute(temp,dest)!=OK:
			DirAccess.remove_absolute(temp);return false
		thumbnail(model,size,snap.get("colors",{})).save_png(path.path_join(stem+".png"))
		var info:=FileAccess.open(path.path_join(stem+".meta"),FileAccess.WRITE)
		if info:info.store_string(JSON.stringify({"name":model.name,"source":String(snap.get("source","")),"size":[size.x,size.y]}));info.close()
		var backups:=Array(DirAccess.get_files_at(path)).filter(func(n):return n.begins_with(snap.id+"-") and n.ends_with(".work.json"))
		backups.sort()
		for i in maxi(0,backups.size()-keep):discard(path.path_join(backups[i]))
	return true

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
			info.legacy=false
		elif not text.strip_edges().is_empty():
			info.name=text
	var saved_at:=FileAccess.get_modified_time(file)
	var source:=String(info.source)
	# 名前がなければ、元のファイル名で補う。
	var label:=String(info.name).strip_edges()
	if label.is_empty():
		label=source.get_file().get_basename() if not source.is_empty() else "名前のない地図"
	var parts:=[label]
	if not source.is_empty():
		parts.append("元：%s" % source.get_file())
	elif info.legacy:
		parts.append("元のファイル：記録なし（古い自動保存）")
	else:
		parts.append("まだ保存していない地図")
	if info.size is Array and info.size.size()==2:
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


# 自動保存のファイル名「地図の名前-時刻-番号.work.json」から、地図ごとのまとまりの名前を取り出す。
static func group_of(file_name: String) -> String:
	var parts:=file_name.trim_suffix(".work.json").rsplit("-",true,2)
	return parts[0] if parts.size()==3 else file_name


func discard(file: String) -> void:
	for extension in [".work.json",".png",".meta"]:
		var path:=file.trim_suffix(".work.json")+String(extension)
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)

func open_list(after_crash:=false) -> void:
	var base:=ProjectSettings.globalize_path(directory)
	var entries:=Array(DirAccess.get_files_at(base)).filter(func(n):return n.ends_with(".work.json"))
	if after_crash and entries.is_empty():
		acknowledge()
		return
	if is_instance_valid(recovery):recovery.popup_centered();return
	recovery=AcceptDialog.new()
	recovery.title="復元できる作業があります" if after_crash else "自動保存から開く"
	recovery.get_ok_button().text="後で"
	var box:=VBoxContainer.new()
	recovery.add_child(box)
	var list:=ItemList.new()
	list.name="RecoveryList"
	list.custom_minimum_size=Vector2(760,260)
	list.fixed_icon_size=Vector2i(56,40)
	box.add_child(list)
	entries.sort();entries.reverse()
	# 同じ地図（同じ自動保存の名前）の古い自動保存はまとめ、一番新しいものだけを並べる。
	var older:={}
	var newest:=[]
	for n in entries:
		var key:=group_of(n)
		if older.has(key):older[key].append(n)
		else:older[key]=[];newest.append(n)
	entries=newest
	for n in entries:
		var file:=base.path_join(n)
		var stem:=file.trim_suffix(".work.json")
		var info:=describe(file)
		# 古い形式の絵は高さだけで真っ黒になりやすいので出さず、文で古い版と分かるようにする。
		var pic:=Image.load_from_file(stem+".png") if FileAccess.file_exists(stem+".png") and not info.legacy else null
		var extra:int=older[group_of(n)].size()
		list.add_item(info.text+("　（古い版のため絵なし）" if info.legacy else "")+("　（同じ地図の古い自動保存 %d件）" % extra if extra>0 else ""),ImageTexture.create_from_image(pic) if pic and not pic.is_empty() else null)
		list.set_item_tooltip(list.item_count-1,info.tooltip)
	if entries.size():list.select(0)
	var row:=HBoxContainer.new();box.add_child(row)
	var restore:Button=ed._button("復元",func():
		var chosen:=list.get_selected_items()
		if chosen.size() and ed._read_tab(base.path_join(entries[chosen[0]]),true)>=0:acknowledge();recovery.hide())
	restore.tooltip_text="名前のない新しいタブとして開きます。元のファイルは変えません。保存するときに保存先を選びます。"
	row.add_child(restore)
	var confirm:=ConfirmationDialog.new()
	confirm.name="RecoveryDiscardConfirm"
	confirm.title="自動保存を捨てる"
	confirm.ok_button_text="捨てる"
	confirm.cancel_button_text="やめる"
	recovery.add_child(confirm)
	confirm.confirmed.connect(func():
		var chosen:=list.get_selected_items()
		if chosen.size():
			for old_name in older[group_of(entries[chosen[0]])]:discard(base.path_join(old_name))
			older[group_of(entries[chosen[0]])]=[]
			discard(base.path_join(entries[chosen[0]]));entries.remove_at(chosen[0]);list.remove_item(chosen[0])
		if entries.size():list.select(0)
		if entries.is_empty():acknowledge();recovery.hide())
	row.add_child(ed._button("捨てる…",func():
		var chosen:=list.get_selected_items()
		if chosen.size():
			confirm.dialog_text="この自動保存を捨てますか？（同じ地図の古い自動保存も一緒に捨てます）\n%s\n捨てると元に戻せません。" % list.get_item_text(chosen[0])
			confirm.popup_centered()))
	var old_total:=0
	for key in older:old_total+=older[key].size()
	var prune_confirm:=ConfirmationDialog.new()
	prune_confirm.name="RecoveryPruneConfirm"
	prune_confirm.title="古い自動保存をまとめて捨てる"
	prune_confirm.ok_button_text="捨てる"
	prune_confirm.cancel_button_text="やめる"
	recovery.add_child(prune_confirm)
	var prune:Button=ed._button("古い自動保存をまとめて捨てる…",func():
		prune_confirm.dialog_text="各地図の一番新しい自動保存だけを残し、古い自動保存 %d件を捨てますか？\n捨てると元に戻せません。" % old_total
		prune_confirm.popup_centered())
	prune.name="RecoveryPrune"
	prune.disabled=old_total==0
	prune.tooltip_text="各地図の一番新しい自動保存だけを残します。" if old_total>0 else "古い自動保存はありません。"
	row.add_child(prune)
	prune_confirm.confirmed.connect(func():
		for key in older:
			for old_name in older[key]:discard(base.path_join(old_name))
			older[key]=[]
		for i in list.item_count:
			list.set_item_text(i,list.get_item_text(i).split("　（同じ地図の古い自動保存")[0])
		prune.disabled=true)
	var later_note:=Label.new()
	later_note.name="RecoveryLaterNote"
	if after_crash:
		later_note.text="「後で」か×で閉じると、次にエディターを開いたときにもう一度聞きます。"
	else:
		later_note.text="「後で」か×で閉じても自動保存は残ります。もう一度開くときは「自動保存から開く」を使ってください。"
	later_note.add_theme_font_size_override("font_size",13)
	later_note.modulate=Color(1,1,1,0.7)
	box.add_child(later_note)
	ed._ui.add_child(recovery)
	recovery.visibility_changed.connect(func():if is_instance_valid(recovery) and not recovery.visible:recovery.queue_free())
	recovery.popup_centered()

func acknowledge() -> void:
	for file in previous_marks:
		if FileAccess.file_exists(file):DirAccess.remove_absolute(file)
	previous_marks.clear()
