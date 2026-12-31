# #3232　既存の通常・加色・回転・反転試験に、GPU側の転送先を使う。
# 描画内容と透明な区画を省いた面積は元の試験と同じ基準で比べる。
extends "res://tests/check_shot_gpu.gd"

var copied := Texture2DRD.new()
var device_image: RID
var expected := PackedByteArray()

# GPUを使えない環境の試験では転送先を作らない。
func _initialize() -> void:
	if RenderingServer.get_rendering_device() == null or not RenderingServer.is_on_render_thread():
		print("SKIP 描画機器付きの実行が必要")
		quit()
		return
	super._initialize()

# 最初の通常描画には従来画像を使い、その後は同じ画素の転送先を使う。
func paint() -> void:
	if not enabled and not device_image.is_valid():
		super.paint()
		return
	if not device_image.is_valid():
		var rd := RenderingServer.get_rendering_device()
		var image := tex.diffuse_texture.get_image()
		expected = tex.diffuse_texture.get_meta("_shot_tiles")
		var fmt := RDTextureFormat.new()
		fmt.width = image.get_width()
		fmt.height = image.get_height()
		fmt.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
		fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
		fmt.add_shareable_format(fmt.format)
		fmt.add_shareable_format(RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB)
		device_image = rd.texture_create(fmt, RDTextureView.new(), [image.get_data()])
		copied.texture_rd_rid = device_image
		copied.set_meta(&"_shot_frame_copy", true)
		tex = CanvasTexture.new()
		tex.diffuse_texture = copied
		tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		root.tree_exiting.connect(_release_frame, CONNECT_ONE_SHOT)
	super.paint()
	if enabled:
		var same: bool = copied.has_meta("_shot_tiles") and copied.get_meta("_shot_tiles") == expected
		print("copied tiles ", same, " ", expected.size())
		if not same or expected.is_empty():
			quit(1)

# 描画側から順に参照を外す。
func _release_frame() -> void:
	tex.diffuse_texture = null
	copied.texture_rd_rid = RID()
	RenderingServer.get_rendering_device().free_rid(device_image)
