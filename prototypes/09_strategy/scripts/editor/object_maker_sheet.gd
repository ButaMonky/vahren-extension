# 物を作る：格子のスプライトシートを分けて、壊れる動き・ふだんの動きに使えるコマ送り素材にする。
#   台帳の "anims" に {"image", "columns", "rows", "frames", "fps"} を書く（読むときに library.gd が横一列に並べ直す）。
#   横一列のシートは columns を書かず frames だけ。連番PNGをまとめる（結合）のは「素材」の「連番PNGを1つのアニメーションにする」。
extends RefCounted

const Library := preload("res://scripts/library.gd")
const MapAnimClip := preload("res://scripts/map_anim_clip.gd")
const Manage := preload("res://scripts/editor/object_maker_library.gd")

var maker
var dialog := ConfirmationDialog.new()
var file_dialog := FileDialog.new()
var preview := TextureRect.new()
var fields := {}
var source := ""


func _init(owner) -> void:
	maker = owner


func build() -> void:
	dialog.name = "ObjectMakerSheetDialog"
	dialog.title = "シートを分けてコマ送りにする"
	dialog.ok_button_text = "素材にする"
	var box := VBoxContainer.new()
	var pick := Button.new()
	pick.name = "ObjectMakerSheetPick"
	pick.text = "シートの PNG を選ぶ…"
	pick.pressed.connect(func(): file_dialog.popup_centered_ratio(0.6))
	box.add_child(pick)
	var grid := GridContainer.new()
	grid.columns = 2
	for spec in [["id", "素材の ID", ""], ["columns", "横に並ぶ数", "4"], ["rows", "縦に並ぶ数", "1"], ["frames", "コマの数（0 で全部）", "0"], ["fps", "1秒のコマ数", "12"]]:
		grid.add_child(maker.editor.make_label(spec[1]))
		var e := LineEdit.new()
		e.name = "ObjectMakerSheet_" + spec[0]
		e.text = spec[2]
		e.custom_minimum_size.x = 200
		e.text_changed.connect(func(_t): _show_cut())
		grid.add_child(e)
		fields[spec[0]] = e
	box.add_child(grid)
	preview.custom_minimum_size = Vector2(320, 120)
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	box.add_child(preview)
	dialog.add_child(box)
	dialog.confirmed.connect(func():
		var err := register(source, _text("id"), int(_text("columns")), int(_text("rows")), int(_text("frames")), float(_text("fps")))
		maker._message.text = err if err != "" else "コマ送り素材「%s」を作りました。壊れる動き・ふだんの動きで選べます" % _text("id"))
	maker.add_child(dialog)
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = PackedStringArray(["*.png ; PNG 画像"])
	file_dialog.title = "分けるシートを選ぶ"
	file_dialog.file_selected.connect(choose)
	maker.add_child(file_dialog)


func open() -> void:
	if (fields.id as LineEdit).text == "" and maker.selected_id != "": (fields.id as LineEdit).text = maker.selected_id + "_anim"
	dialog.popup_centered(Vector2i(460, 420))


func _text(key: String) -> String:
	return (fields[key] as LineEdit).text.strip_edges()


func choose(path: String) -> void:
	source = path
	if _text("id") == "": (fields.id as LineEdit).text = path.get_file().get_basename()
	_show_cut()


# 分けた結果を横一列で下見する
func _show_cut() -> void:
	var img := _load(source)
	if img == null:
		preview.texture = null
		return
	var strip := Library.split_grid(img, maxi(1, int(_text("columns"))), int(_text("rows")), int(_text("frames")))
	preview.texture = ImageTexture.create_from_image(strip) if strip != null else null


func _load(path: String) -> Image:
	if path == "": return null
	var img := Image.load_from_file(path) if not path.begins_with("res://") else Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty(): return null
	img.convert(Image.FORMAT_RGBA8)
	return img


# シートを世界の anims フォルダへ写し、台帳に登録する。うまくいけば空、だめなら理由
func register(path: String, id: String, columns: int, rows: int, frames: int, fps: float) -> String:
	id = id.strip_edges()
	if id == "" or not id.is_valid_identifier(): return "素材の ID は英数字と _ で付けてください"
	var img := _load(path)
	if img == null: return "シートの画像を読めません"
	columns = maxi(1, columns)
	var strip := Library.split_grid(img, columns, rows, frames)
	if strip == null: return "シートを分けられません（升の数か画像の大きさを確かめてください）"
	var lib_path: String = maker.root.path_join(maker.world).path_join("library.json")
	var lib := Library.load_world(maker.world, maker.root)
	if lib.is_empty(): lib = {"format": "vahren-library", "version": 1, "world": maker.world, "objects": {}, "anims": {}}
	if not lib.get("anims") is Dictionary: lib["anims"] = {}
	var dir: String = maker.root.path_join(maker.world).path_join("anims")
	DirAccess.make_dir_recursive_absolute(dir)
	if img.save_png(dir.path_join(id + ".png")) != OK: return "画像を保存できません"
	var count := strip.get_width() / (img.get_width() / columns)
	var rec := {"image": "anims/%s.png" % id, "frames": count, "fps": clampf(fps, 1.0, 60.0)}
	if columns > 1:
		rec["columns"] = columns
		rec["rows"] = rows if rows > 0 else ceili(float(count) / columns)
	lib.anims[id] = rec
	Manage.backup(lib_path, maker.world)
	var text := JSON.stringify(lib, "	", false) + "\n"
	var ok: bool = maker.editor.files.write_text(lib_path, text) if maker.editor.get("files") != null else maker._write_plain(lib_path, text)
	if not ok: return "台帳を保存できません：" + lib_path
	MapAnimClip.invalidate()
	maker._library = Library.load_world(maker.world, maker.root)
	maker._clip_ids = maker._frame_sources()
	if maker.selected_id != "": maker._show_record()
	return ""
