// 元の絵を描かずに透明にする。円形配置・ランダム配置では、写しだけを上に重ねて描く（cutscene_scene_pieces.gd）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

void fragment() {
	COLOR = vec4(0.0);
}
