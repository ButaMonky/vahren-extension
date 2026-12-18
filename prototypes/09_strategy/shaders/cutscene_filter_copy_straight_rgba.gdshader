// One unmodulated copy into the private first pass of the layer-effect graph.
// The owner supplies straight or already opaque RGBA. Premultiplied sources are not admitted here.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

void fragment() {
	COLOR = texture(TEXTURE, UV);
}
