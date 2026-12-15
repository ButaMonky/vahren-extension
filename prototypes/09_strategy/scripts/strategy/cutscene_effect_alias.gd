# フィルタ効果の別名は帯の別名と同じ置き場で、種類と候補を分ける。
extends RefCounted

const Aliases := preload("cutscene_alias.gd")
const Dialog := preload("cutscene_effect_alias_dialog.gd")
const Attached := preload("cutscene_attached_effects.gd")
const EXTENSION := "effect"
const COMMAND := "エイリアスを作成"


static func open(board: Control, item: Dictionary) -> void:
	if not is_instance_valid(board) or Attached.index_of(board, item) < 0:
		return
	var labels := Dialog.LABELS.duplicate()
	for entry: Dictionary in Aliases.entries(EXTENSION):
		if not entry.label.is_empty() and not labels.has(entry.label):
			labels.append(entry.label)
	Dialog.new().open(board, item.filter_name, labels, _save.bind(board, item))


static func _save(alias: String, label: String, overwrite: bool, board: Control, item: Dictionary) -> String:
	if not is_instance_valid(board) or Attached.index_of(board, item) < 0:
		return "対象のフィルタ効果を選び直してください。"
	var reserved := Aliases.builtin_names()
	reserved.merge(Attached.Filters.Fields.ROWS)
	var problem := Aliases.name_problem(alias, reserved)
	if not problem.is_empty():
		return problem
	if not overwrite and FileAccess.file_exists(Aliases.path_for(alias, EXTENSION)):
		return "overwrite"
	var copy := item.duplicate(true)
	copy.enabled = true
	return Aliases._store(alias, EXTENSION, label, {"effect": copy}, reserved)


# 設定一覧と追加先で、同じ検査を通った効果ファイルだけを使う。
static func registered() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in Aliases.entries(EXTENSION):
		var data := Aliases._read(entry.path, EXTENSION)
		if Attached.valid([data.get("effect")]) and not Attached.Filters.Fields.ROWS.has(entry.name):
			entry.effect = data.effect
			result.append(entry)
	return result


# 追加先の元の候補で絞り込み、メニューごとに保存した設定を保持する。
static func extend(tree: Array, snapshots: Dictionary) -> Array:
	var entries := registered()
	if entries.is_empty():
		return tree
	var available := {}
	Aliases._collect(tree, available)
	var result := tree.duplicate(true)
	for entry: Dictionary in entries:
		if not available.has(entry.effect.filter_name) or available.has(entry.name):
			continue
		var branch := result
		for part: String in entry.label.split("\\", false):
			branch = Aliases._branch(branch, part)
		branch.append(entry.name)
		snapshots[entry.name] = entry.effect
	return result
