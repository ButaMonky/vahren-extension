# Godot の通常の画像読込に加え、16ビットPNGは行フィルタを戻して浮動小数の画像に保つ。
extends RefCounted

static func number(data: PackedByteArray,at: int) -> int:
	return (data[at]<<24)|(data[at+1]<<16)|(data[at+2]<<8)|data[at+3]

static func word(n: int) -> PackedByteArray:
	return PackedByteArray([(n>>24)&255,(n>>16)&255,(n>>8)&255,n&255])

static func paeth(a: int,b: int,c: int) -> int:
	var p := a+b-c
	var da := absi(p-a)
	var db := absi(p-b)
	var dc := absi(p-c)
	return a if da<=db and da<=dc else (b if db<=dc else c)

static func load_image(path: String) -> Image:
	if path.get_extension().to_lower() != "png": return Image.load_from_file(path)
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size()<33 or bytes[24]!=16: return Image.load_from_file(path)
	var width := number(bytes,16)
	var height := number(bytes,20)
	var channels: int = {0:1,2:3,4:2,6:4}.get(bytes[25],0)
	if channels==0 or width<1 or height<1 or width*height>16777216: return null
	var transparent := PackedByteArray()
	var streams := PackedByteArray()
	var pos := 8
	while pos+12<=bytes.size():
		var n := number(bytes,pos)
		if n<0 or n>bytes.size()-pos-12: return null
		var tag := bytes.slice(pos+4,pos+8).get_string_from_ascii()
		if tag=="tRNS": transparent=bytes.slice(pos+8,pos+8+n)
		if tag=="IDAT": streams.append_array(bytes.slice(pos+8,pos+8+n))
		pos+=n+12
	var passes := [[0,0,1,1]] if bytes[28]==0 else [[0,0,8,8],[4,0,8,8],[0,4,4,8],[2,0,4,4],[0,2,2,4],[1,0,2,2],[0,1,1,2]]
	var bpp := channels*2
	var expected := 0
	for pass_info in passes:
		var cols := ceili(float(width-pass_info[0])/pass_info[2])
		var rows := ceili(float(height-pass_info[1])/pass_info[3])
		if cols>0 and rows>0: expected+=(1+cols*bpp)*rows
	var raw := streams.decompress(expected,FileAccess.COMPRESSION_DEFLATE)
	if raw.size()!=expected: return null
	var img := Image.create_empty(width,height,false,Image.FORMAT_RGBAF)
	pos=0
	for pass_info in passes:
		var cols := ceili(float(width-pass_info[0])/pass_info[2])
		if cols<=0: continue
		var stride := cols*bpp
		var prior := PackedByteArray()
		prior.resize(stride)
		for y in range(pass_info[1],height,pass_info[3]):
			var kind := raw[pos]
			if kind>4: return null
			var row := raw.slice(pos+1,pos+1+stride)
			pos+=1+stride
			for j in stride:
				var left := row[j-bpp] if j>=bpp else 0
				var above := prior[j]
				var diagonal := prior[j-bpp] if j>=bpp else 0
				var bias := 0
				match kind:
					1: bias=left
					2: bias=above
					3: bias=(left+above)/2
					4: bias=paeth(left,above,diagonal)
				row[j]=(row[j]+bias)&255
			for x in cols:
				var color := Color.WHITE
				for ch in channels:
					var j := x*bpp+2*ch
					var v := ((row[j]<<8)|row[j+1])/65535.0
					if channels<=2:
						if ch==0: color=Color(v,v,v,1)
						else: color.a=v
					else: color[ch]=v
				if not transparent.is_empty() and transparent==row.slice(x*bpp,(x+1)*bpp): color.a=0
				img.set_pixel(pass_info[0]+x*pass_info[2],y,color)
			prior=row
	img.set_meta("gray16",channels<=2)
	return img

static func chunk(tag: String,body: PackedByteArray) -> PackedByteArray:
	var payload := tag.to_ascii_buffer()+body
	var crc := 0xffffffff
	for b in payload:
		crc ^= b
		for _k in 8: crc=(crc>>1)^(0xedb88320 if crc&1 else 0)
	return word(body.size())+payload+word(crc^0xffffffff)

static func save_height(path: String,l: Dictionary,bits: int,alpha: bool,stretch: bool) -> Error:
	var size: Vector2i=l.size
	var lo := 0.0
	var hi := 255.0
	if stretch:
		lo=INF
		hi=-INF
		for v in l.heights:
			lo=minf(lo,v)
			hi=maxf(hi,v)
	var channels := 2 if alpha else 1
	var raw := PackedByteArray()
	var max_value := (1<<bits)-1
	for y in size.y:
		raw.append(0)
		for x in size.x:
			var i := x+y*size.x
			for ch in channels:
				var v := (float(l.heights[i])-lo)/maxf(hi-lo,0.000001)
				if ch==1: v=1 if l.influence.is_empty() else float(l.influence[i])
				var sample := roundi(clampf(v,0,1)*max_value)
				if bits==16: raw.append(sample>>8)
				raw.append(sample&255)
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file: return FileAccess.get_open_error()
	file.store_buffer(PackedByteArray([137,80,78,71,13,10,26,10]))
	file.store_buffer(chunk("IHDR",word(size.x)+word(size.y)+PackedByteArray([bits,4 if alpha else 0,0,0,0])))
	file.store_buffer(chunk("IDAT",raw.compress(FileAccess.COMPRESSION_DEFLATE)))
	file.store_buffer(chunk("IEND",PackedByteArray()))
	return file.get_error()
