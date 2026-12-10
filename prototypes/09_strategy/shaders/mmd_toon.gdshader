// MMD の描き方（段6）。MMD の標準の式にそろえる：
//   色 ＝ (材質の環境色 ＋ 材質の拡散色) × 絵 × スフィア × トゥーン ＋ 照り（スペキュラ）
// トゥーンは「光の当たり方（法線と光の向きの内積）」で階調の絵を引く：明るい側は上（白）、陰は下（陰の色）。
// 光は Godot のライト（3Dの段の光源）を使う。複数の光にも効く。環境光は材質の環境色で表すので使わない。
// この元の形は「不透明・裏を消す」。mmd_model.gd が、透明（MMD_ALPHA）・両面（MMD_DOUBLE）の印を付けた形も作る。
shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;
//@VARIANT

uniform vec4 diffuse : source_color = vec4(1.0);
uniform vec3 ambient : source_color = vec3(0.0);
uniform vec3 specular_color : source_color = vec3(0.0);
uniform float specular_power = 5.0;
uniform bool use_texture = false;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform int sphere_mode = 0;            // 0 なし・1 乗算・2 加算
uniform sampler2D sphere_texture : source_color, filter_linear, repeat_disable;
uniform bool use_toon = true;
uniform sampler2D toon_texture : source_color, filter_linear, repeat_disable;
uniform float alpha_cut = 0.0;          // 0 より大きければ、その濃さより薄い所を描かない

varying vec3 view_normal;

void vertex() {
	view_normal = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 tex = use_texture ? texture(albedo_texture, UV) : vec4(1.0);
	vec3 color = tex.rgb;
	if (sphere_mode > 0) {
		// スフィア：見る向きから見た法線で絵を引く（金属や髪の照りを絵で描く）。
		vec2 suv = view_normal.xy * vec2(0.5, -0.5) + 0.5;
		vec3 sph = texture(sphere_texture, suv).rgb;
		color = sphere_mode == 1 ? color * sph : color + sph;
	}
	ALBEDO = color;
	float a = diffuse.a * tex.a;
	if (alpha_cut > 0.0 && a < alpha_cut) {
		discard;
	}
#ifdef MMD_ALPHA
	ALPHA = a;
#endif
}

void light() {
	float lambert = dot(NORMAL, LIGHT);
	// 材質の色（MMD では光が白いとき 環境色＋拡散色）。
	vec3 base = clamp(ambient + diffuse.rgb, 0.0, 1.0);
	vec3 toon = use_toon ? texture(toon_texture, vec2(0.5, clamp(0.5 - lambert * 0.5, 0.01, 0.99))).rgb : vec3(clamp(lambert, 0.0, 1.0));
	DIFFUSE_LIGHT += base * toon * ATTENUATION * LIGHT_COLOR / PI;
	if (specular_power > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float s = pow(max(dot(NORMAL, h), 0.0), specular_power);
		SPECULAR_LIGHT += specular_color * s * ATTENUATION * LIGHT_COLOR / PI;
	}
}
