extends SceneTree
const Library = preload("res://scripts/library.gd")
const Clip = preload("res://scripts/map_anim_clip.gd")
var ok := 0
var ng := 0
func ck(v: bool, s: String) -> void:
 if v: ok += 1
 else: ng += 1
 print("658 ",v," ",s)
func settle() -> void:
 for i in 5: await process_frame
func _initialize() -> void:
 call_deferred("run")
func click(c: BaseButton) -> void:
 var p: Vector2 = c.get_global_transform_with_canvas() * (c.size * 0.5)
 var m := InputEventMouseMotion.new()
 m.position = p
 m.global_position = p
 root.push_input(m,true)
 for down: bool in [true,false]:
  var e := InputEventMouseButton.new()
  e.position = p
  e.global_position = p
  e.button_index = MOUSE_BUTTON_LEFT
  e.pressed = down
  e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
  root.push_input(e,true)
 await settle()
func open_choice(ed: Node, phrase: String, paths: PackedStringArray) -> bool:
 var button: Button
 for b: Node in ed.find_children("*","Button",true,false):
  if b.is_visible_in_tree() and b.text.contains(phrase):
   button = b
   break
 if button == null:
  print("658 button not found",phrase," mode=",ed.mode)
  return false
 var connected: Array[int] = []
 button.pressed.connect(func(): connected.append(1))
 await click(button)
 print("658 button event=",connected," caption=",button.text)
 if connected != [1]: return false
 var dlg: FileDialog
 for f: Node in ed.find_children("*","FileDialog",true,false):
  if not f.is_queued_for_deletion() and f.file_mode == FileDialog.FILE_MODE_OPEN_FILES: dlg = f; break
 if dlg == null: return false
 dlg.files_selected.emit(paths)
 if is_instance_valid(dlg): dlg.hide()
 await settle()
 return true
func foot(entry: Dictionary) -> Vector2:
 var at: Array = entry.foot
 return Vector2(float(at[0]),float(at[1]))
func run() -> void:
 root.gui_embed_subwindows = true
 root.size = Vector2i(1920,1080)
 await settle()
 var ed: Node = load("res://scenes/editor.tscn").instantiate()
 root.add_child(ed)
 await settle()
 ed.new_tab(24,16)
 ed.set_mode("assets")
 await settle()
 var tool = ed.tools[ed._tool_numbers.tool_assets]
 tool.world = "__isolated658_%d" % OS.get_process_id()
 tool.tab = 1
 ed._select_tool(ed.tool_i)
 await settle()
 var folder := ProjectSettings.globalize_path("user://")
 var seq := PackedStringArray()
 var sheet := Image.create_empty(16,8,false,Image.FORMAT_RGBA8)
 for i: int in 2:
  var frame := Image.create_empty(8,8,false,Image.FORMAT_RGBA8)
  frame.fill_rect(Rect2i(2,2,4,6),Color(1,0,0,1) if i == 0 else Color(0,0,1,0.5))
  var path := folder.path_join("fixture_%d.png" % (2 if i == 0 else 10))
  frame.save_png(path)
  seq.append(path)
  sheet.blit_rect(frame,Rect2i(0,0,8,8),Vector2i(i*8,0))
 var sp := folder.path_join("sheet.png")
 sheet.save_png(sp)
 seq.reverse()
 ck(await open_choice(ed,"\u9023\u756aPNG\u30921",seq),"real sequence button and file chooser signal")
 ck(await open_choice(ed,"\u6a2a\u306b\u4e26\u3093\u3060 PNG",PackedStringArray([sp])),"real sheet button and file chooser signal")
 var a := Clip.from_art(Library.load_anim("fixture"))
 var b := Clip.from_art(Library.load_anim("sheet"))
 ck(a.has("images") and b.has("images"),"both assets reopened via game clip resolver")
 if not a.is_empty() and not b.is_empty():
  ck(a.images.size() == 2 and b.images.size() == 2,"two frames each")
  ck(a.images[0].get_data() == b.images[0].get_data() and a.images[1].get_data() == b.images[1].get_data(),"same RGB, alpha and natural order")
  ck(a.images[1].get_pixel(2,2).a > 0.49 and a.images[1].get_pixel(2,2).a < 0.51 and a.images[1].get_pixel(0,0).a == 0,"half/zero alpha")
  ck(Clip.frame_at(a,0.0)==0 and Clip.frame_at(b,0.0)==0 and Clip.frame_at(a,0.10)==1 and Clip.frame_at(b,0.10)==1 and Clip.frame_at(a,0.17)==0 and Clip.frame_at(b,0.17)==0,"same temporal loop")
  var overlays:=SubViewport.new()
  overlays.size=Vector2i(32,32)
  overlays.render_target_update_mode=SubViewport.UPDATE_ALWAYS
  root.add_child(overlays)
  for i: int in 2:
   var track: Dictionary = [a,b][i]
   var r := TextureRect.new()
   overlays.add_child(r)
   r.texture=track.frames[0]
   r.position=Vector2(8+16*i,16)-track.foot
  await RenderingServer.frame_post_draw
  await RenderingServer.frame_post_draw
  var rendered:=overlays.get_texture().get_image()
  var rows: Array[int]=[]
  for x: int in [8,24]:
   var bottom := -1
   for y: int in 32:
    if rendered.get_pixel(x,y).r > 0.8 and rendered.get_pixel(x,y).g < 0.1: bottom=y
   rows.append(bottom)
  print("658 foot sequence=",a.foot," sheet=",b.foot," actual_bottom=",rows)
  ck(rows[0]>=0 and rows[1]>=0,"actual rendered comparison")
  ck(rows[0]==rows[1],"equal ground anchor for equal art")
 var libpath := ProjectSettings.globalize_path(Library.root_dir().path_join(tool.world).path_join("library.json"))
 var lib: Dictionary = Library.load_world(tool.world)
 if not lib.get("anims",{}).has("sheet"):
  quit(1)
  return
 var old_bytes := FileAccess.get_file_as_bytes(libpath.get_base_dir().path_join(lib.anims.sheet.image))
 lib.anims.sheet.foot = [2,3]
 var f := FileAccess.open(libpath,FileAccess.WRITE)
 f.store_string(JSON.stringify(lib))
 f.close()
 var odd := Image.create_empty(17,8,false,Image.FORMAT_RGBA8)
 odd.fill(Color.GREEN)
 var single := Image.create_empty(8,8,false,Image.FORMAT_RGBA8)
 single.fill(Color.YELLOW)
 var odd_name := folder.path_join("odd.png")
 var single_name := folder.path_join("single.png")
 odd.save_png(odd_name)
 single.save_png(single_name)
 ck(await open_choice(ed,"\u6a2a\u306b\u4e26\u3093\u3060 PNG",PackedStringArray([sp,odd_name,single_name])),"existing basename and two negative controls through same button")
 var now: Dictionary = Library.load_world(tool.world)
 ck(foot(now.anims.sheet)==Vector2(2,3) and FileAccess.get_file_as_bytes(libpath.get_base_dir().path_join(now.anims.sheet.image))==old_bytes,"explicit existing foot and original PNG unchanged")
 ck(now.anims.has("sheet_2") and foot(now.anims.sheet_2)==Vector2(4,7),"repeat import creates new ID with new default rather than modifying original")
 ck(int(now.anims.odd.frames)==2 and foot(now.anims.odd)==Vector2(4,6),"noninteger-ratio sheet still uses old inferred count and foot")
 ck(int(now.anims.single.frames)==1 and foot(now.anims.single)==Vector2(4,6),"single square remains on old default")
 print("658 inventory ",JSON.stringify(now.anims)," old-byte-equal=",FileAccess.get_file_as_bytes(libpath.get_base_dir().path_join(now.anims.sheet.image))==old_bytes)
 var sandbox := libpath.get_base_dir()
 var anims := sandbox.path_join("anims")
 for name: String in DirAccess.get_files_at(anims):
  if name.get_extension()=="png": DirAccess.remove_absolute(anims.path_join(name))
 DirAccess.remove_absolute(anims)
 DirAccess.remove_absolute(libpath)
 DirAccess.remove_absolute(sandbox)
 print("TOTAL658 ok=",ok," ng=",ng)
 quit(int(ng>0))
