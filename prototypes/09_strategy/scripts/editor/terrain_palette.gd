# 世界の素材フォルダーに、名前付きの組と地形IDの順序を保存する。
# 描画の地形・直前の地形・グラデーションの終点は、開いているパレットで管理する。
extends RefCounted

signal changed

const World := preload("../terrain_world.gd")
const FILE := "terrain_palettes.json"
const BASIC := "基本"
const DEFAULT_IDS := ["grass", "dirt", "sand", "water", "rock", "forest", "snow", "unset"]

# 地形と物で同じ台帳を使う。物のパレットはこの4つだけを差し替える（object_palette.gd）。
var file_name := FILE
var default_ids: Array = DEFAULT_IDS
var format_name := "vahren-terrain-palettes"
var label := "地形パレット"
var active_group := BASIC
var selected := ""
var previous := ""
var gradient_end := ""
var world := ""
var _root := ""
var _ed
var _definitions := {}
var _groups := {}
var _last_selected := {}
var _pending_choices := {}
var _read_error := ""
var _disk_text := ""
var _disk_exists := false


# 地図が使う世界と、上書きを反映した地形の一覧を参照する。
func _init() -> void:
	_groups = {BASIC: default_ids.duplicate()}


func sync_world(ed) -> void:
	bind_world(ed, ed.map.world, ed.map.terrain_defs)


# 地形作成画面では地図と異なる世界の組も開ける。
func bind_world(ed, world_name: String, definitions: Dictionary) -> void:
	_ed = ed
	if not ed.tree_exiting.is_connected(flush_selection):
		ed.tree_exiting.connect(flush_selection)
	var next_world := "共通" if world_name.is_empty() else world_name
	if next_world != world or _root != ed.terrain_library_root:
		flush_selection()
		world = next_world
		_root = ed.terrain_library_root
		_pending_choices.clear()
		_read_groups()
		active_group = _fallback_group()
		selected = ""
		previous = ""
		gradient_end = ""
	elif World.valid_world(world):
		# 地形作成画面と地図が交互に同じ世界を使ったとき、別の画面で保存した選択も戻す。
		var path := _root.path_join(world).path_join(file_name)
		if _disk_changed(path):
			_read_groups()
			_last_selected.merge(_valid_choices(_pending_choices, _groups), true)
			if not _groups.has(active_group): active_group = _fallback_group()
			selected = ""
	_definitions = definitions
	_reconcile()
	changed.emit()


# 使える地形だけを返す。世界の定義が一時的に無くても台帳の元の順序は残す。
func ids() -> Array[String]:
	var result: Array[String] = []
	for id in _groups.get(active_group, []):
		if _definitions.get(id) is Dictionary:
			result.append(id)
	return result


# 組の選び欄には作成順に名前を並べる。
func group_names() -> Array:
	return _groups.keys()


# 古い作業ファイルや、すでに削除した組は「基本」、無ければ先頭の組で開く。
func _fallback_group() -> String:
	return BASIC if _groups.has(BASIC) else _groups.keys()[0]


# 削除・切替後に、選択と終点を表示中の組に収める。
func _reconcile() -> void:
	var available := ids()
	if not available.has(selected):
		selected = _last_selected.get(active_group, "")
		if not available.has(selected):
			selected = "" if available.is_empty() else available[0]
	if not available.has(previous) or previous == selected:
		previous = ""
	if not available.has(gradient_end):
		gradient_end = "unset" if available.has("unset") else ("" if available.is_empty() else available.back())


# 作業ファイルやタブを開く操作では、未保存の印を付けない。
func restore_group(group: String) -> void:
	_activate(group if _groups.has(group) else _fallback_group())
	changed.emit()


# 組を切り替えたら、その組で最後に選んだ地形を選び直す。
func _activate(group: String) -> void:
	if active_group != group:
		previous = selected
		selected = ""
	active_group = group
	_reconcile()


# 選択が実際に変わった場合だけ、Xで使う直前の地形を更新する。
func _select(id: String) -> void:
	if selected != id:
		previous = selected
		selected = id
	if _last_selected.get(active_group) != id:
		_last_selected[active_group] = id
		_pending_choices[active_group] = id


# 絵を押す操作と数字キーを同じ入口で扱う。
func select(id: String) -> bool:
	if id not in ids(): return false
	_select(id)
	changed.emit()
	return true


# スポイトや一覧から追加した地形をそのまま選ぶ。すでにある地形は重複させない。
func add(id: String) -> bool:
	if not _definitions.get(id) is Dictionary: return false
	if _groups[active_group].has(id): return select(id)
	var next := _groups.duplicate(true)
	next[active_group].append(id)
	if not _save(next): return false
	_select(id)
	_reconcile()
	changed.emit()
	return true


# 地形をこの組から外す。世界の素材自体は削除しない。
func remove(id: String) -> bool:
	var next := _groups.duplicate(true)
	if not next[active_group].has(id): return false
	next[active_group].erase(id)
	if not _save(next): return false
	_reconcile()
	changed.emit()
	return true


# 表示中の地形を指定の位置へ移す。定義が見つからない地形も台帳に保持する。
func move(id: String, to_index: int) -> bool:
	var available := ids()
	if id not in available or to_index < 0 or to_index >= available.size(): return false
	if available[to_index] == id: return true
	available.erase(id)
	available.insert(to_index, id)
	var next := _groups.duplicate(true)
	var items: Array = next[active_group]
	var visible_index := 0
	for index in items.size():
		if _definitions.get(items[index]) is Dictionary:
			items[index] = available[visible_index]
			visible_index += 1
	if not _save(next): return false
	changed.emit()
	return true


# 組を選び、地図タブに保存する組名を更新する。
func choose_group(group: String) -> bool:
	if not _groups.has(group): return false
	if group == active_group: return true
	flush_selection()
	if not _groups.has(group): return false
	_activate(group)
	_store_active_group()
	changed.emit()
	return true


# 新しい名前を検査し、同名の組の内容を保護する。
func _valid_new_name(group: String) -> bool:
	if group.is_empty(): return _error("組の名前を入力してください")
	if _groups.has(group): return _error("同じ名前の組がすでにあります")
	return true


# 空の組を作成する。
func create_group(group: String) -> bool:
	return _add_group(group.strip_edges(), [])


# 現在の並びで別の組を作成する。
func duplicate_group(group: String) -> bool:
	return _add_group(group.strip_edges(), _groups[active_group].duplicate(), active_group)


# 作成・複製の結果を先に保存し、新しい組に切り替える。
func _add_group(group: String, items: Array, copy_choice_from := "") -> bool:
	if not _valid_new_name(group): return false
	var next := _groups.duplicate(true)
	next[group] = items
	if not _save(next, copy_choice_from, group): return false
	return choose_group(group)


# 組の位置を保ったまま名前を変え、開いている同じ世界の地図にも反映する。
func rename_group(new_name: String) -> bool:
	var group := new_name.strip_edges()
	if group == active_group: return true
	if not _valid_new_name(group): return false
	var next := {}
	for key in _groups:
		next[group if key == active_group else key] = _groups[key]
	if not _save(next, active_group, group): return false
	_update_other_docs(active_group, group)
	return choose_group(group)


# 他の組が残る場合だけ削除し、古い組を使っていたタブを残っている組へ移す。
func delete_group() -> bool:
	if _groups.size() <= 1: return _error("最後の組は削除できません")
	var next := _groups.duplicate(true)
	next.erase(active_group)
	if not _save(next): return false
	var fallback := _fallback_group()
	_update_other_docs(active_group, fallback)
	return choose_group(fallback)


# Xで現在と直前の地形を往復する。
func swap_previous() -> bool:
	return select(previous)


# グラデーションの終点は現在の組から選ぶ。
func set_gradient_end(id: String) -> bool:
	if id not in ids(): return false
	gradient_end = id
	changed.emit()
	return true


# グラデーションの始点と終点を一度に入れ替える。
func swap_gradient() -> bool:
	if selected.is_empty() or gradient_end.is_empty(): return false
	var start := selected
	_select(gradient_end)
	gradient_end = start
	changed.emit()
	return true


# 現在の地図の組を変えた場合に、作業ファイルの保存対象とする。
func _store_active_group() -> void:
	if _ed.doc_i < 0 or self != _ed._height_ui.palette: return
	_ed.docs[_ed.doc_i].palette_group = active_group
	_ed.dirty = true
	_ed._update_title()


# 同じ組を使っていた休止中のタブにも改名・削除を反映する。
func _update_other_docs(old_group: String, new_group: String) -> void:
	for index in _ed.docs.size():
		var doc = _ed.docs[index]
		if index == _ed.doc_i or doc.map_snapshot == null or doc.palette_group != old_group: continue
		var doc_world: String = doc.map_snapshot.world
		if ("共通" if doc_world.is_empty() else doc_world) != world: continue
		doc.palette_group = new_group
		doc.dirty = true
		_ed._map_tabs.set_tab_title(index, doc.title())


# 破損した台帳と未作成の台帳を区別して、破損時の上書きを防ぐ。
func _read_groups() -> void:
	_groups = {BASIC: default_ids.duplicate()}
	_last_selected = {}
	_disk_text = ""
	_disk_exists = false
	_read_error = ""
	if not World.valid_world(world):
		_read_error = label + "の世界名が正しくありません"
		return
	var path := _root.path_join(world).path_join(file_name)
	if not FileAccess.file_exists(path): return
	_disk_exists = true
	_disk_text = FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(_disk_text) == OK and json.data is Dictionary:
		var data: Dictionary = json.data
		if data.get("version") == 1 and data.get("format") == format_name and _valid_groups(data.get("groups")):
			_groups = data.groups
			if data.get("last_selected") is Dictionary:
				_last_selected = _valid_choices(data.last_selected, _groups)
			return
	_read_error = "世界「%s」の%sを読み込めません" % [world, label]
	_error(_read_error)


# 読み込む組の名前・地形ID・重複を検査する。
func _valid_groups(groups: Variant) -> bool:
	if not groups is Dictionary or groups.is_empty(): return false
	for group in groups:
		if group.strip_edges().is_empty() or not groups[group] is Array: return false
		var seen := {}
		for id in groups[group]:
			if not id is String or id.is_empty() or seen.has(id): return false
			seen[id] = true
	return true


# 既存の組に実際に入っている地形だけを最後の選択として使う。
func _valid_choices(choices: Dictionary, groups: Dictionary) -> Dictionary:
	var valid := {}
	for group in groups:
		if groups[group].has(choices.get(group)):
			valid[group] = choices[group]
	return valid


# クリックごとの書き込みを避け、組・タブ・世界の切替、作業保存、終了時にまとめて保存する。
func flush_selection() -> void:
	if not _pending_choices.is_empty():
		_save(_groups, "", "", true)


# 未作成と空ファイルも区別して、別の画面や外部での変更を調べる。
func _disk_changed(path: String) -> bool:
	var exists := FileAccess.file_exists(path)
	return exists != _disk_exists or (exists and FileAccess.get_file_as_string(path) != _disk_text)


# 別画面で記録した選択に、この画面の変更分を重ねてから台帳を丸ごと差し替える。
func _save(next: Dictionary, choice_from := "", choice_to := "", choices_only := false) -> bool:
	if not _read_error.is_empty(): return _error(_read_error)
	var directory := _root.path_join(world)
	if DirAccess.make_dir_recursive_absolute(directory) != OK: return _error(label + "の保存先を作れません")
	var path := directory.path_join(file_name)
	if _disk_changed(path):
		var old_groups := _groups
		_read_groups()
		_last_selected.merge(_valid_choices(_pending_choices, _groups), true)
		if not _read_error.is_empty() or old_groups != _groups:
			restore_group(active_group)
			if not _read_error.is_empty(): return false
			if not choices_only:
				return _error(label + "が別の画面で変更されました。もう一度操作してください")
			next = _groups
	var choices := _last_selected.duplicate()
	choices.merge(_pending_choices, true)
	if choices.has(choice_from):
		choices[choice_to] = choices[choice_from]
	choices = _valid_choices(choices, next)
	var content := JSON.stringify({"format":format_name, "version":1, "groups":next, "last_selected":choices}, "\t", false) + "\n"
	if not _ed.files.write_text(path, content): return _error(label + "を保存できません")
	_disk_text = content
	_disk_exists = true
	_groups = next
	_last_selected = choices
	_pending_choices.clear()
	return true


# 入力や読み書きの失敗をエディターの通知欄に表示する。
func _error(message: String) -> bool:
	_ed._message(message)
	return false
