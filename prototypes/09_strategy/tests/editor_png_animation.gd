# 連番の順序・透明度・再読込と、従来のシートを同じコマ列として扱えることを調べる。
extends SceneTree
const Lib := preload("res://scripts/library.gd")
const Clip := preload("res://scripts/map_anim_clip.gd")
const Assets := preload("res://scripts/editor/tool_assets.gd")
var ok:=0
var ng:=0

func check(label:String, result:bool) -> void:
	if result: ok+=1
	else: ng+=1
	print(("OK " if result else "NG ")+label)

func _initialize() -> void:
	var legacy:=Clip.get_clip("boulder")
	check("既存の岩のシートを8コマで開く",legacy.get("frames",[]).size()==8)
	for id:String in ["poison_bubbles","snowman_crush"]:
		var clip:=Clip.get_clip(id)
		var same:bool=clip.get("frames",[]).size()==6
		for i in clip.get("frames",[]).size():
			var image:=Image.load_from_file(ProjectSettings.globalize_path("res://library/共通/anims/%s/%03d.png" % [id,i+1]))
			image.convert(Image.FORMAT_RGBA8)
			same=same and image.get_data()==clip.images[i].get_data() and clip.frames[i].atlas==clip.frames[0].atlas
		check(id+"の6枚の順序・透明な画素・共通アトラス",same)
	var root_dir:=OS.get_temp_dir().path_join("vahren-anim-sequence-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(root_dir)
	var paths:=PackedStringArray()
	for n in [10,2]:
		var file:=root_dir.path_join("泡_%d.png"%n)
		var image:=Image.create_empty(5,4,false,Image.FORMAT_RGBA8)
		image.set_pixel(2,3,Color.RED if n==2 else Color.BLUE)
		image.save_png(file)
		paths.append(file)
	var err:=Assets.import_sequence(paths,"見本",root_dir)
	var result:=Lib.load_anim("泡",root_dir)
	var sheet:Image=result.get("_img")
	check("取り込んで開き直すと2→10の順、同じ足元",err=="" and result.get("foot",[]).size()==2 and result.foot[0]==2 and result.foot[1]==3 and sheet!=null and sheet.get_pixel(2,3)==Color.RED and sheet.get_pixel(7,3)==Color.BLUE)
	var extra:=Image.create_empty(2,2,false,Image.FORMAT_RGBA8)
	var other:=root_dir.path_join("泡_11.png")
	extra.save_png(other)
	paths.append(other)
	var before:=Lib.load_world("見本",root_dir)
	check("異なる寸法を混ぜても以前の素材を保持",Assets.import_sequence(paths,"見本",root_dir)!="" and Lib.load_world("見本",root_dir)==before)
	var world:=root_dir.path_join("見本")
	for file in paths: DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(world.path_join("anims/泡.png"))
	DirAccess.remove_absolute(world.path_join("anims"))
	DirAccess.remove_absolute(world.path_join("library.json"))
	DirAccess.remove_absolute(world)
	DirAccess.remove_absolute(root_dir)
	print("連番PNG・シート：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
