# 物のパレット。地形のパレットと同じ台帳の仕組みで、世界の素材フォルダーに
# 名前付きの組と物IDの並びを保存する（object_palettes.json）。
extends "terrain_palette.gd"

const OBJECT_FILE := "object_palettes.json"
const OBJECT_DEFAULT_IDS := ["tree_round", "tree_pine", "bush", "rock_big", "house", "house_small", "wall_wood", "wall_stone", "wall_tower", "stairs_stone", "torch", "flag_blue"]


func _init() -> void:
	file_name = OBJECT_FILE
	default_ids = OBJECT_DEFAULT_IDS
	format_name = "vahren-object-palettes"
	label = "物のパレット"
	_groups = {BASIC: default_ids.duplicate()}


# 地図で使える物の定義（素材ライブラリと地形の景観物）を参照する。
func sync_world(ed) -> void:
	bind_world(ed, ed.map.world, ed.map.object_defs)


# グラデーションの終点は物では使わない。空のままにする。
func _reconcile() -> void:
	super._reconcile()
	gradient_end = ""


# 物の組は作業ファイルに記録しない（地形の組だけが地図タブに残る）。
func _store_active_group() -> void:
	pass
