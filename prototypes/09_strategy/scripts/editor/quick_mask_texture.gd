extends RefCounted
var mask:EditorSelectionMask
var revision:=-1
var texture:Texture2DArray
var pixels:=PackedInt32Array()
var tiles:Array[Image]=[]
var tile_size:=32
var columns:=1
var x_counts:=PackedInt32Array()
var y_counts:=PackedInt32Array()

func sync(source:EditorSelectionMask) -> void:
	if mask==source and revision==source.revision:return
	mask=source;revision=mask.revision
	var dims:=mask.dimensions
	tile_size=maxi(32,ceili(maxi(dims.x,dims.y)/16.0))
	columns=ceili(float(dims.x)/tile_size)
	x_counts.resize(dims.x);x_counts.fill(0);y_counts.resize(dims.y);y_counts.fill(0)
	pixels.resize(mask.values.size());pixels.fill(0)
	var bytes:=PackedByteArray();bytes.resize(pixels.size())
	if mask.active:
		for i in bytes.size():
			var w:=mask.values[i]
			if w>0:x_counts[i%dims.x]+=1;y_counts[i/dims.x]+=1
			pixels[i]=roundi(w*255);bytes[i]=pixels[i]
	var source_image:=Image.create_from_data(dims.x,dims.y,false,Image.FORMAT_R8,bytes)
	tiles.clear()
	for i in columns*ceili(float(dims.y)/tile_size):
		var start:=Vector2i(i%columns,i/columns)*tile_size
		var tile:=Image.create_empty(tile_size,tile_size,false,Image.FORMAT_R8)
		tile.blit_rect(source_image,Rect2i(start,Vector2i.ONE*tile_size).intersection(Rect2i(Vector2i.ZERO,dims)),Vector2i.ZERO)
		tiles.append(tile)
	texture=Texture2DArray.new();texture.create_from_images(tiles)

func update(area:Rect2i,bytes:PackedByteArray) -> void:
	var changed:={}
	for y in area.size.y:
		for x in area.size.x:
			var cell:=area.position+Vector2i(x,y);var i:=cell.y*mask.dimensions.x+cell.x
			var v:=bytes[y*area.size.x+x];var tile:=cell.y/tile_size*columns+cell.x/tile_size
			var change:=int(v>0)-int(mask.values[i]>0)
			x_counts[cell.x]+=change;y_counts[cell.y]+=change
			mask.values[i]=v/255.;pixels[i]=v
			tiles[tile].set_pixelv(cell%tile_size,Color(v/255.,0,0));changed[tile]=true
	for i:int in changed:texture.update_layer(tiles[i],i)
	mask.active=true;mask.revision+=1;revision=mask.revision

func bounds() -> Rect2i:
	var l:=0;var r:=x_counts.size()-1;var t:=0;var b:=y_counts.size()-1
	while l<=r and x_counts[l]==0:l+=1
	if l>r:return Rect2i()
	while x_counts[r]==0:r-=1
	while y_counts[t]==0:t+=1
	while y_counts[b]==0:b-=1
	return Rect2i(l,t,r-l+1,b-t+1)

func bind(mat:ShaderMaterial) -> void:
	mat.set_shader_parameter("mask_tiles",texture)
	mat.set_shader_parameter("mask_tile",tile_size)
