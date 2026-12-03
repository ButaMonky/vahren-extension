# 作品の識別と素材の付け替えは保存済みの進行や元ファイルに触れずに行う。
extends SceneTree

const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const FILE := "シナリオ.json"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var assets = Assets.new()
	if _check(assets.has_method("portable_identity") and assets.has_method("with_relative_save_paths")
			and assets.has_method("resolve_portable_save"), "作品の識別・相対保存・付け替えが可能"):
		_exercise(assets)
		_exercise_work_lifecycle(assets)
	print("作品の移設セーブ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _exercise(assets: Variant) -> void:
	var temporary := OS.get_temp_dir().path_join("v431-model-%d" % OS.get_process_id())
	var source := temporary.path_join("old")
	var destination := temporary.path_join("receiver/world")
	DirAccess.make_dir_recursive_absolute(source.path_join("assets"))
	DirAccess.make_dir_recursive_absolute(destination.get_base_dir())
	var path := source.path_join(FILE)
	_put(path, '{"format":"vahren-strategy","name":"水門","portable_assets":1}')
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color.AQUAMARINE)
	image.save_png(source.path_join("assets/world.png"))
	_put(source.path_join("assets/field.json"), '{"format":"vahren-map","size":[4,4]}')
	var identity: Dictionary = assets.portable_identity(path)
	_check(identity.get("path") == path and identity.get("sha256") == FileAccess.get_sha256(path),
		"同梱作品JSONの絶対場所と照合値を記録")
	var background := source.path_join("assets/world.png")
	var map := source.path_join("assets/field.json")
	var saved := {
		"version": 1, "seed": 451, "story": {"battle_won": true}, "round": 23,
		"scenario": {"map_image": background, "bases": [_base("east", map)], "persons": []},
		"bases": [_base("new_during_play", map), _base("builtin", "maps/st_field.json")],
		"persons": [], "portable_work": identity,
	}
	var original := saved.duplicate(true)
	var copy: Dictionary = assets.with_relative_save_paths(saved)
	_check(saved == original and copy.scenario.map_image == "./assets/world.png"
			and copy.scenario.bases[0].maps.default == "./assets/field.json"
			and copy.bases[0].maps.default == "./assets/field.json"
			and copy.bases[1].maps.default == "maps/st_field.json",
		"元の進行を変更せず、埋め込み作品と進行で増えた拠点の両方を相対参照にする")
	var original_load: Dictionary = assets.resolve_portable_save(copy)
	_check(original_load.problem == "" and original_load.data.scenario.map_image == background,
		"元の場所では通常ロードのまま素材を再解決")
	_check(DirAccess.rename_absolute(source, destination) == OK and not FileAccess.file_exists(path),
		"元の場所を外し、別の親へ移設")
	var lost: Dictionary = assets.resolve_portable_save(copy)
	_check(lost.problem.contains("作品") and lost.data.is_empty(), "元の場所がないと再開を保留")
	var chosen := destination.path_join(FILE)
	var resolved: Dictionary = assets.resolve_portable_save(copy, chosen)
	_check(resolved.problem == "" and resolved.data.scenario.map_image == destination.path_join("assets/world.png")
			and resolved.data.bases[0].maps.default == destination.path_join("assets/field.json")
			and resolved.data.portable_work.path == chosen and resolved.data.story == saved.story
			and resolved.data.seed == saved.seed and resolved.data.round == saved.round
			and copy.portable_work == identity and copy.scenario.map_image == "./assets/world.png",
		"選んだ作品だけで進行を復元し、元のセーブと現在の進行を改変しない")
	var other := destination.path_join("other.json")
	_put(other, '{"format":"vahren-strategy","name":"水門","portable_assets":1,"other":true}')
	var rejected: Dictionary = assets.resolve_portable_save(copy, other)
	_check(rejected.problem.contains("異なる") and rejected.data.is_empty(),
		"名前が同じ別作品は照合値で拒否")
	var broken := copy.duplicate(true)
	broken.bases[0].maps.default = "./assets/../outside.json"
	var unsafe: Dictionary = assets.resolve_portable_save(broken, chosen)
	_check(unsafe.problem.contains("場所") and unsafe.data.is_empty(), "同梱外を指す相対参照を拒否")
	_put(destination.path_join("assets/field.json"), "{}")
	var corrupt: Dictionary = assets.resolve_portable_save(copy, chosen)
	_check(corrupt.problem.contains("戦場") and corrupt.problem.contains("field.json") and corrupt.data.is_empty(),
		"同じファイル名の地図でないJSONを戦闘前に拒否")
	DirAccess.remove_absolute(destination.path_join("assets/field.json"))
	var missing: Dictionary = assets.resolve_portable_save(copy, chosen)
	_check(missing.problem.contains("field.json") and missing.data.is_empty(),
		"選んだ作品の進行中戦場が足りないと再開を保留")
	_check(FileAccess.get_sha256(chosen) == identity.sha256, "元の作品JSONを書き換えない")
	for child: String in [other, chosen, destination.path_join("assets/world.png"),
			destination.path_join("assets"), destination, destination.get_base_dir(), temporary]:
		DirAccess.remove_absolute(child)


func _exercise_work_lifecycle(assets: Variant) -> void:
	var root := OS.get_temp_dir().path_join("v431-identity-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(root)
	var old_art := root.path_join("以前の背景.png")
	var new_art := root.path_join("新しい背景.png")
	var alternate_art := root.path_join("別の新しい背景.png")
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color.AQUAMARINE)
	image.save_png(old_art)
	image.fill(Color.ORANGE)
	image.save_png(new_art)
	image.fill(Color.PURPLE)
	image.save_png(alternate_art)
	var author := Document.new()
	author.begin_new()
	author.data.map_image = old_art
	var original := root.path_join("original")
	var branch := root.path_join("copy")
	var alternate := root.path_join("another-copy")
	var path := original.path_join(FILE)
	if not _check(author.export_portable(original) == OK, "新規作品を同梱形式で書き出す"):
		return
	var origin: Dictionary = assets.portable_identity(path)
	if not _check(String(origin.get("id", "")).length() == 32, "新しい同梱作品に固有の識別子を発行"):
		return
	var same := Document.new()
	_check(same.open(path) == OK and FileAccess.get_sha256(path) == origin.sha256,
		"作品は開くだけで書き換わらない")
	var old_package_art: String = same.data.map_image
	var saved: Dictionary = assets.with_relative_save_paths({"scenario": same.data, "bases": [], "persons": [],
		"portable_work": origin, "story": {"battle_won": true}})
	same.data.map_image = new_art
	_check(same.save(path) == OK and assets.portable_identity(path).id == origin.id
			and FileAccess.get_sha256(path) != origin.sha256, "作者の編集保存で版だけが変わる")
	var adjusted: Dictionary = assets.resolve_portable_save(saved)
	_check(adjusted.problem.is_empty() and adjusted.data.scenario.map_image == old_package_art
			and adjusted.data.portable_work.sha256 == origin.sha256,
		"元の場所では編集保存後も、記録した版の進行と素材で再開")
	var current_hash := FileAccess.get_sha256(path)
	same.data.name = null
	_check(same.save(path) != OK and FileAccess.get_sha256(path) == current_hash,
		"失敗した上書きでは旧版のファイルと識別子を保つ")
	same.data.name = author.data.name
	var collision := original.path_join("書き込み先の既存フォルダー.json")
	DirAccess.make_dir_absolute(collision)
	_check(same.save(collision) != OK and FileAccess.get_sha256(path) == current_hash,
		"差し替え失敗でも元の作品はそのまま")
	DirAccess.remove_absolute(collision)
	_check(same.export_portable(branch) == OK and assets.portable_identity(branch.path_join(FILE)).id == origin.id,
		"同じ作品の別フォルダーへの再書き出しは識別子を保持")
	var repacked := Document.new()
	var repacked_path := branch.path_join(FILE)
	var imported: Dictionary = assets.resolve_portable_save(saved, repacked_path)
	_check(repacked.open(repacked_path) == OK
			and FileAccess.get_sha256(repacked.data.map_image) == FileAccess.get_sha256(new_art)
			and imported.problem.is_empty()
			and FileAccess.get_sha256(imported.data.scenario.map_image) == FileAccess.get_sha256(old_art),
		"再書き出しで新しい背景と、旧セーブのための未参照素材を混同しない")
	var branch_save: Dictionary = assets.with_relative_save_paths({"scenario": repacked.data, "bases": [], "persons": [],
		"portable_work": assets.portable_identity(repacked_path)})
	same.data.map_image = alternate_art
	_check(same.export_portable(alternate) == OK, "同じ作品を別の新素材で再書き出しできる")
	var wrong_asset: Dictionary = assets.resolve_portable_save(branch_save, alternate.path_join(FILE))
	_check(wrong_asset.problem.contains(String(branch_save.scenario.map_image).get_file()) and wrong_asset.data.is_empty(),
		"別々の再書き出しに追加した異なる素材を同じ名前で解決しない")
	var draft := root.path_join("別作品.json")
	var other := root.path_join("independent")
	_check(repacked.save(draft) == OK and not JSON.parse_string(FileAccess.get_file_as_string(draft)).has("portable_work_id")
			and not repacked.data.has("portable_work_id") and repacked.export_portable(other) == OK
			and assets.portable_identity(other.path_join(FILE)).id != origin.id,
		"別フォルダーへの単独保存から書き出すと、独立作品になる")
	var original_text := FileAccess.get_file_as_string(path)
	_put(path, FileAccess.get_file_as_string(other.path_join(FILE)))
	var rejected: Dictionary = assets.resolve_portable_save(saved)
	_check(rejected.problem.contains("異なる") and rejected.data.is_empty(),
		"同じ名前・同じ場所でも異なる識別子を拒否")
	_put(path, original_text)
	for package: String in [original, branch, alternate, other]:
		for asset: String in DirAccess.get_files_at(package.path_join("assets")):
			DirAccess.remove_absolute(package.path_join("assets").path_join(asset))
		DirAccess.remove_absolute(package.path_join("assets"))
		DirAccess.remove_absolute(package.path_join(FILE))
		DirAccess.remove_absolute(package)
	for leftover: String in [old_art, new_art, alternate_art, draft, root]:
		DirAccess.remove_absolute(leftover)


func _base(id: String, map: String) -> Dictionary:
	return {"id": id, "name": id, "maps": {"default": map}}


func _put(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok
