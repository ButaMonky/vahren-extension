# 持ち運んだ作品の戦場を修復し、元の作品を保ったまま再び持ち運べることを確かめる。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const STOCK := "res://data/strategy/scenario.json"
const FIELD := "res://data/maps/st_field.json"
const MISSING := "./assets/0001.json"
const MAP_NAME := "修復後の戦場"

var _ok := 0
var _ng := 0
var _folder := ""
var _first := ""
var _second := ""


func _initialize() -> void:
	call_deferred("_run")


# 同じ欠落ファイルを、異なる拠点・季節で使う作品を用意する。
func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://scenario-asset-repair-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	var source := _folder.path_join("original/シナリオ.json")
	var prepared := DirAccess.make_dir_recursive_absolute(_folder.path_join("original/assets"))
	if not _check(prepared == OK, "検証用フォルダーを作る"):
		_finish()
		return
	var scenario: Dictionary = Loader.load_json(STOCK)
	scenario.name = "欠落戦場を修復する作品"
	scenario.portable_assets = 1
	_first = scenario.bases[0].id
	_second = scenario.bases[1].id
	scenario.bases[0].name = "石畳の宿"
	scenario.bases[0].maps = {"default": "maps/st_field.json", "winter": MISSING}
	scenario.bases[1].name = "風見の砦"
	scenario.bases[1].maps = {"default": MISSING}
	if not _check(_write_json(source, scenario), "欠落した戦場を参照する作品を書き出す"):
		_finish()
		return
	var original := FileAccess.get_file_as_string(source)

	var doc = Document.new()
	_check(doc.open(STOCK) == OK, "正常な作品を開く")
	var active: Dictionary = doc.data.duplicate(true)
	_check(doc.open(source) != OK and doc.data == active, "通常の読込は欠落を拒み、開いていた作品を保つ")
	if not _check(doc.has_method("asset_issues") and doc.has_method("repair_asset"),
			"欠落した素材を作品内で修復できる"):
		_finish()
		return
	_check_rejected_inputs(doc, scenario, active)
	if not _check(doc.open(source, true, true) == OK, "編集用に欠落した作品を読み込む"):
		_finish()
		return
	var winter := _issue_for(doc.asset_issues(), _first, "winter")
	var shared := _issue_for(doc.asset_issues(), _second, "default")
	if not _check(not winter.is_empty() and not shared.is_empty() and doc.asset_issues().size() == 2,
			"同じ欠落でも石畳の宿と風見の砦の使用欄を個別に示す"):
		_finish()
		return
	_check(winter.original_path == MISSING and shared.original_path == MISSING,
		"両方の使用欄に保存されていた相対パスを示す")
	var separate := _folder.path_join("修復後.json")
	var exported := _folder.path_join("portable")
	_check(not String(doc.validate_assets()).is_empty(), "修復が済むまで試遊の素材検査を通さない")
	_check(doc.save(separate) != OK and not FileAccess.file_exists(separate),
		"欠落したまま保存してもファイルを作らない")
	_check(doc.export_portable(exported) != OK and not DirAccess.dir_exists_absolute(exported),
		"欠落したまま書き出してもフォルダーを作らない")

	var invalid := _folder.path_join("invalid-map.json")
	var replacement := _folder.path_join("replacement.json")
	var replacement_ref := ProjectSettings.localize_path(replacement)
	var map: Dictionary = Loader.load_json(FIELD)
	map.name = MAP_NAME
	if not _check(_write_json(invalid, {"format": "other"}) and _write_json(replacement, map),
			"誤った地図と正しい差し替え用地図を用意する"):
		_finish()
		return
	var before_repair: Dictionary = doc.data.duplicate(true)
	_check(not doc.repair_asset(winter, invalid) and doc.data == before_repair,
		"戦場の形式が違うファイルではどの使用欄も変えない")
	_check(doc.repair_asset(winter, replacement), "石畳の宿の冬の戦場だけを差し替える " + doc.problem)
	_check(doc.get_base(_first).maps.default == "maps/st_field.json"
		and doc.get_base(_first).maps.winter == replacement_ref
		and doc.asset_issues().size() == 1
		and not _issue_for(doc.asset_issues(), _second, "default").is_empty(),
		"標準の戦場と別拠点を変えず、残った欠落を示す")
	_check(not String(doc.validate_assets()).is_empty(), "片方だけ修復しても素材検査を通さない")

	_check(doc.open(source, true, true) == OK, "元の作品から一括修復をやり直す")
	winter = _issue_for(doc.asset_issues(), _first, "winter")
	_check(doc.repair_asset(winter, replacement, true) and doc.asset_issues().is_empty()
		and doc.get_base(_first).maps.default == "maps/st_field.json"
		and doc.get_base(_first).maps.winter == replacement_ref and doc.get_base(_second).maps.default == replacement_ref,
		"同じ欠落パスの二つの使用欄だけを一括で差し替える")
	_check(String(doc.validate_assets()).is_empty(), "修復後は試遊の素材検査を通る")
	var saved = Document.new()
	_check(doc.save(separate) == OK and saved.open(separate) == OK
		and saved.get_base(_second).maps.default == replacement_ref, "修復後に別名で保存して読み直せる")
	_check(FileAccess.get_file_as_string(source) == original
		and not FileAccess.file_exists(source.get_base_dir().path_join("assets/0001.json")),
		"元の作品ファイルも欠落していた素材の場所も変更しない")
	_check_portable(doc, exported, replacement)
	_finish()


# 欠落で修復を始めても、後続する不正な相対パスや形式は拒む。
func _check_rejected_inputs(doc, scenario: Dictionary, active: Dictionary) -> void:
	var invalid := _folder.path_join("unsafe.json")
	var probe := scenario.duplicate(true)
	probe.bases[1].maps.default = "./assets/../outside.json"
	_check(_write_json(invalid, probe) and doc.open(invalid, true, true) != OK
		and doc.data == active, "先に欠落があってもフォルダー外を指す相対パスを拒む")
	probe.format = "other"
	_check(_write_json(invalid, probe) and doc.open(invalid, true, true) != OK
		and doc.data == active, "作品形式が違うファイルは修復として開かない")


# 修復先の素材を消し、移動した出力だけで作品と地図を読む。
func _check_portable(doc, exported: String, replacement: String) -> void:
	var received := _folder.path_join("received")
	if not _check(doc.export_portable(exported) == OK and DirAccess.rename_absolute(exported, received) == OK
			and DirAccess.remove_absolute(replacement) == OK, "修復した作品を書き出し、移動して差し替え元を外す"):
		return
	var reopened = Document.new()
	if not _check(reopened.open(received.path_join("シナリオ.json")) == OK, "移動先の作品を通常の読込で開く"):
		return
	var first_path: String = reopened.get_base(_first).maps.winter
	var second_path: String = reopened.get_base(_second).maps.default
	_check(first_path == second_path and first_path.get_base_dir() == received.path_join("assets")
		and FileAccess.file_exists(first_path) and Loader.load_json(first_path).name == MAP_NAME,
		"両拠点の修復済み戦場を出力先の同じ素材から読める")


# 使用欄の順序に頼らず、拠点と季節で一つの行を選ぶ。
func _issue_for(issues: Array, base_id: String, slot: String) -> Dictionary:
	for issue: Dictionary in issues:
		if issue.id == base_id and issue.slot == slot:
			return issue
	return {}


func _write_json(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	return file.get_error() == OK


func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + label)
	return ok


# 検証用フォルダーの中で、この試験が作った場所だけを片付ける。
func _finish() -> void:
	for folder: String in ["original", "portable", "received"]:
		var child := _folder.path_join(folder)
		var assets := child.path_join("assets")
		if DirAccess.dir_exists_absolute(assets):
			for file_name: String in DirAccess.get_files_at(assets):
				DirAccess.remove_absolute(assets.path_join(file_name))
			DirAccess.remove_absolute(assets)
		DirAccess.remove_absolute(child.path_join("シナリオ.json"))
		DirAccess.remove_absolute(child)
	for file_name: String in ["unsafe.json", "修復後.json", "invalid-map.json", "replacement.json"]:
		DirAccess.remove_absolute(_folder.path_join(file_name))
	DirAccess.remove_absolute(_folder)
	print("戦場の欠落と作品の修復　成功 %d、失敗 %d" % [_ok, _ng])
	quit(0 if _ng == 0 else 1)
