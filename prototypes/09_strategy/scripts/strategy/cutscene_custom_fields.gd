# AviUtl2 2.1.21a カスタムオブジェクトの設定。実機保存順と標準設定の値域。
extends RefCounted

const NAMES := {
	"custom_wave": "音声波形表示",
	"custom_rays": "集中線",
	"custom_counter": "カウンター",
	"custom_lens": "レンズフレア",
	"custom_cloud": "雲",
	"custom_stars": "星",
	"custom_snow": "雪",
	"custom_rain": "雨",
	"custom_debris": "ランダム小物配置(カメラ制御)",
	"custom_trail": "ライン(移動軌跡)",
	"custom_sector": "扇型",
	"custom_polygon": "多角形",
	"custom_flare": "フレア",
	"custom_water": "水面",
}

# 数値項目は名前、下限、上限、刻み、既定値。
const NUMBERS := {
	# 音声波形表示
	"custom_wave_width": ["横幅", 10.0, 4000.0, 1, 800.0],
	"custom_wave_height": ["高さ", 10.0, 4000.0, 1, 400.0],
	"custom_wave_position": ["再生位置", 0.0, 20000.0, 0.001, 0.0],
	"custom_wave_speed": ["再生速度", -2000.0, 2000.0, 0.01, 100.0],
	"custom_wave_volume": ["音量", 0.0, 1000.0, 0.01, 100.0],
	"custom_wave_res_x": ["横解像度", -2147483648.0, 2147483647.0, 1, 0.0],
	"custom_wave_res_y": ["縦解像度", -2147483648.0, 2147483647.0, 1, 0.0],
	"custom_wave_gap_x": ["横スペース", -2147483648.0, 2147483647.0, 1, 0.0],
	"custom_wave_gap_y": ["縦スペース", -2147483648.0, 2147483647.0, 1, 0.0],
	# 集中線
	"custom_rays_density": ["濃さ", 0.0, 100.0, 0.1, 40.0],
	"custom_rays_speed": ["速さ", 0.0, 100.0, 0.1, 25.0],
	"custom_rays_center": ["中心幅", 0.0, 2000.0, 0.1, 300.0],
	# カウンター
	"custom_counter_start": ["初期値", -9999.0, 9999.0, 0.1, 0.0],
	"custom_counter_speed": ["速度", -1000.0, 1000.0, 0.1, 1.0],
	"custom_counter_size": ["サイズ", 1.0, 1000.0, 0.1, 34.0],
	# レンズフレア
	"custom_lens_x": ["方向X", -2000.0, 2000.0, 0.1, 350.0],
	"custom_lens_y": ["方向Y", -2000.0, 2000.0, 0.1, 300.0],
	"custom_lens_size": ["サイズ", 10.0, 1000.0, 0.1, 230.0],
	"custom_lens_intensity": ["光芒強さ", 0.0, 1.0, 0.01, 0.5],
	"custom_lens_length": ["光芒長さ", 0.0, 10.0, 0.1, 1.3],
	"custom_lens_count": ["光芒数", 0.0, 100.0, 1, 30.0],
	"custom_lens_zoom": ["光芒拡大率", 0.0, 10.0, 0.1, 1.1],
	"custom_lens_speed": ["光芒変化速度", 0.0, 10.0, 0.1, 1.1],
	"custom_lens_ring_strength": ["虹輪強さ", 0.0, 1.0, 0.01, 0.6],
	"custom_lens_ring_zoom": ["虹輪拡大率", 0.0, 10.0, 0.1, 1.2],
	"custom_lens_ring_open": ["虹輪開閉率", 0.0, 10.0, 0.1, 1.1],
	"custom_lens_ring_count": ["虹輪数", 0.0, 5.0, 1, 1.0],
	"custom_lens_halo_strength": ["光輪強さ", 0.0, 1.0, 0.01, 0.15],
	"custom_lens_halo_scale": ["光輪拡大率", 0.0, 10.0, 0.1, 1.0],
	"custom_lens_blink": ["点滅", 0.0, 1.0, 0.01, 0.2],
	"custom_lens_rotation": ["形状角度", -3600.0, 3600.0, 0.01, 20.0],
	# 雲
	"custom_cloud_speed": ["速度", 0.0, 50.0, 0.1, 8.0],
	"custom_cloud_direction": ["方向", -180.0, 180.0, 0.1, 0.0],
	"custom_cloud_density": ["濃さ", 0.0, 100.0, 0.1, 50.0],
	"custom_cloud_tilt": ["傾き", 0.0, 90.0, 0.1, 0.0],
	"custom_cloud_depth": ["空気遠近", 0.0, 200.0, 0.1, 100.0],
	"custom_cloud_shape": ["形状", 0.0, 10.0, 0.1, 4.0],
	"custom_cloud_change": ["変化速度", 0.0, 50.0, 0.1, 4.0],
	"custom_cloud_resolution": ["解像度", 10.0, 100.0, 0.1, 30.0],
	"custom_cloud_offset": ["位置補正", -100.0, 100.0, 0.1, 25.0],
	# 星
	"custom_stars_count": ["個数", 1.0, 5000.0, 0.1, 1500.0],
	"custom_stars_speed": ["速度", -50.0, 50.0, 0.1, 6.0],
	"custom_stars_spread": ["広がり", 0.0, 50.0, 0.1, 12.0],
	"custom_stars_depth": ["奥行き", 0.0, 50.0, 0.1, 20.0],
	"custom_stars_size": ["サイズ", 1.0, 100.0, 0.1, 30.0],
	"custom_stars_fade_in": ["フェードイン時間", 0.0, 10.0, 0.01, 0.15],
	"custom_stars_fade_out": ["フェードアウト時間", 0.0, 10.0, 0.01, 0.15],
	# 雪
	"custom_snow_count": ["個数", 1.0, 5000.0, 0.1, 1500.0],
	"custom_snow_speed": ["速度", -50.0, 50.0, 0.1, 8.0],
	"custom_snow_direction": ["方向", -50.0, 50.0, 0.1, 0.0],
	"custom_snow_sway": ["ゆらぎ幅", 0.0, 20.0, 0.1, 2.0],
	"custom_snow_sway_speed": ["ゆらぎ速度", 0.0, 20.0, 0.1, 2.0],
	"custom_snow_depth": ["奥行き", 0.0, 100.0, 0.1, 15.0],
	"custom_snow_size": ["サイズ", 1.0, 100.0, 0.1, 15.0],
	# 雨
	"custom_rain_count": ["個数", 1.0, 4000.0, 0.1, 1200.0],
	"custom_rain_speed": ["速度", -10.0, 10.0, 0.1, 4.0],
	"custom_rain_direction": ["方向", -100.0, 100.0, 0.1, 40.0],
	"custom_rain_spread": ["拡散", 0.0, 100.0, 0.1, 20.0],
	"custom_rain_depth": ["奥行き", 0.0, 50.0, 0.1, 10.0],
	"custom_rain_length": ["長さ", 0.1, 5.0, 0.1, 4.0],
	# ランダム小物配置(カメラ制御)
	"custom_debris_count": ["数", 1.0, 2000.0, 0.1, 1000.0],
	"custom_debris_range": ["範囲", 0.0, 80000.0, 0.1, 4000.0],
	"custom_debris_size": ["サイズ", 1.0, 1000.0, 0.1, 20.0],
	"custom_debris_spin": ["回転速度", 0.0, 1000.0, 0.1, 50.0],
	# ライン(移動軌跡)
	"custom_trail_width": ["ライン幅", 2.0, 200.0, 0.1, 16.0],
	"custom_trail_tip": ["先端", 0.0, 500.0, 0.1, 48.0],
	"custom_trail_angle": ["先端角度", 0.0, 360.0, 0.01, 0.0],
	"custom_trail_offset": ["先端位置補正", -500.0, 500.0, 0.1, 70.0],
	"custom_trail_speed": ["固定速度", 0.0, 100.0, 0.01, 0.0],
	"custom_trail_interval": ["描画間隔", 0.0, 1000.0, 0.1, 10.0],
	"custom_trail_minimum": ["最小間隔", 0.0, 1000.0, 1, 2.0],
	"custom_trail_main": ["主線描画(%)", 0.0, 100.0, 0.1, 100.0],
	"custom_trail_helper": ["補助描画(%)", 0.0, 100.0, 0.1, 0.0],
	# 扇型
	"custom_sector_angle": ["中心角", 0.0, 360.0, 0.1, 270.0],
	"custom_sector_size": ["サイズ", 0.0, 2000.0, 0.1, 100.0],
	"custom_sector_width": ["ライン幅", 0.0, 2000.0, 0.1, 2000.0],
	# 多角形
	"custom_polygon_width": ["ライン幅", 2.0, 100.0, 1, 20.0],
	"custom_polygon_count": ["頂点数", 2.0, 16.0, 1, 3.0],
	"custom_polygon_size": ["固定ｻｲｽﾞ", 0.0, 2000.0, 1, 0.0],
	"custom_polygon_aspect": ["縦横比", -100.0, 100.0, 0.1, 0.0],
	"custom_polygon_repeat": ["繰り返し描画数", 1.0, 100.0, 1, 1.0],
	"custom_polygon_divide": ["繰り返し分周", 1.0, 100.0, 1, 1.0],
	# フレア
	"custom_flare_size": ["サイズ", 10.0, 1000.0, 0.1, 300.0],
	"custom_flare_length": ["光芒長さ", 0.0, 200.0, 0.1, 85.0],
	"custom_flare_count": ["光芒数", 0.0, 100.0, 0.1, 35.0],
	"custom_flare_intensity": ["光芒強さ", 0.0, 1.0, 0.01, 0.5],
	"custom_flare_speed": ["光芒変化速度", 0.0, 10.0, 0.1, 0.2],
	"custom_flare_horizontal": ["水平光芒", 0.0, 2000.0, 0.1, 800.0],
	"custom_flare_height": ["水平光芒高さ", 0.0, 10.0, 0.01, 0.1],
	"custom_flare_lines": ["水平光芒数", 1.0, 8.0, 1, 1.0],
	"custom_flare_blink": ["点滅", 0.0, 1.0, 0.1, 0.0],
	# 水面
	"custom_water_speed": ["速度", 0.0, 100.0, 0.1, 5.0],
	"custom_water_direction": ["方向", -180.0, 180.0, 0.1, -120.0],
	"custom_water_waves": ["波紋", 0.0, 100.0, 0.1, 30.0],
	"custom_water_tilt": ["傾き", 0.0, 90.0, 0.1, 0.0],
	"custom_water_width": ["波紋幅", 0.0, 100.0, 1, 5.0],
	"custom_water_offset": ["波紋位置", 0.0, 1000.0, 1, 300.0],
	"custom_water_wave_speed": ["波紋速度", 0.0, 100.0, 1, 20.0],
	"custom_water_blur": ["水平境界ぼかし", 0.0, 1000.0, 1, 5.0],
	"custom_water_resolution": ["解像度", 0.0, 100.0, 1, 50.0],
	"custom_water_align": ["位置補正", 0.0, 100.0, 1, 25.0],
}

# 通常の数値・色と選択欄・チェックを同じ順序で並べる。
const ORDER := {
	"custom_wave": [
		"custom_wave_width", "custom_wave_height", "custom_wave_position", "custom_wave_speed",
		"custom_wave_volume", "ファイル", "color", "波形のプリセット",
		"スペクトラム表示", "ミラー表示", "custom_wave_res_x", "custom_wave_res_y",
		"custom_wave_gap_x", "custom_wave_gap_y",
	],
	"custom_rays": [
		"custom_rays_density", "custom_rays_speed", "custom_rays_center", "color",
	],
	"custom_counter": [
		"custom_counter_start", "custom_counter_speed", "custom_counter_size", "表示形式",
		"フォント名", "装飾タイプ", "color", "outline_color",
	],
	"custom_lens": [
		"custom_lens_x", "custom_lens_y", "custom_lens_size", "custom_lens_intensity",
		"custom_lens_length", "custom_lens_count", "custom_lens_zoom", "custom_lens_speed",
		"custom_lens_ring_strength", "custom_lens_ring_zoom", "custom_lens_ring_open", "custom_lens_ring_count",
		"custom_lens_halo_strength", "custom_lens_halo_scale", "custom_lens_blink", "custom_lens_rotation",
		"形状", "color", "光輪ｽｸﾘｰﾝ合成",
	],
	"custom_cloud": [
		"custom_cloud_speed", "custom_cloud_direction", "custom_cloud_density", "custom_cloud_tilt",
		"custom_cloud_depth", "custom_cloud_shape", "custom_cloud_change", "custom_cloud_resolution",
		"custom_cloud_offset", "color",
	],
	"custom_stars": [
		"custom_stars_count", "custom_stars_speed", "custom_stars_spread", "custom_stars_depth",
		"custom_stars_size", "color", "形状", "custom_stars_fade_in",
		"custom_stars_fade_out",
	],
	"custom_snow": [
		"custom_snow_count", "custom_snow_speed", "custom_snow_direction", "custom_snow_sway",
		"custom_snow_sway_speed", "custom_snow_depth", "custom_snow_size", "color",
		"形状", "単一オブジェクト化",
	],
	"custom_rain": [
		"custom_rain_count", "custom_rain_speed", "custom_rain_direction", "custom_rain_spread",
		"custom_rain_depth", "custom_rain_length", "color", "単一オブジェクト化",
	],
	"custom_debris": [
		"custom_debris_count", "custom_debris_range", "custom_debris_size", "custom_debris_spin",
		"color", "形状", "ランダム色",
	],
	"custom_trail": [
		"custom_trail_width", "custom_trail_tip", "custom_trail_angle", "custom_trail_offset",
		"先端図形", "custom_trail_speed", "custom_trail_interval", "custom_trail_minimum",
		"custom_trail_main", "custom_trail_helper", "color",
	],
	"custom_sector": [
		"custom_sector_angle", "custom_sector_size", "custom_sector_width", "color",
	],
	"custom_polygon": [
		"color", "custom_polygon_width", "custom_polygon_count", "custom_polygon_size",
		"custom_polygon_aspect", "custom_polygon_repeat", "custom_polygon_divide", "座標",
		"簡易塗り潰し",
	],
	"custom_flare": [
		"custom_flare_size", "custom_flare_length", "custom_flare_count", "custom_flare_intensity",
		"custom_flare_speed", "custom_flare_horizontal", "custom_flare_height", "custom_flare_lines",
		"custom_flare_blink", "color",
	],
	"custom_water": [
		"custom_water_speed", "custom_water_direction", "custom_water_waves", "custom_water_tilt",
		"custom_water_width", "custom_water_offset", "custom_water_wave_speed", "custom_water_blur",
		"custom_water_resolution", "custom_water_align", "color",
	],
}

const COLORS := {
	"custom_wave": {"color": ["波形の色", "#ffffffff"]},
	"custom_rays": {"color": ["色", "#ffffffff"]},
	"custom_counter": {"color": ["文字色", "#ffffffff"], "outline_color": ["影・縁色", "#000000ff"]},
	"custom_lens": {"color": ["光芒色", "#ffffffff"]},
	"custom_cloud": {"color": ["色", "#ffffffff"]},
	"custom_stars": {"color": ["色", "#ddddffff"]},
	"custom_snow": {"color": ["色", "#ffffffff"]},
	"custom_rain": {"color": ["色", "#ffffffff"]},
	"custom_debris": {"color": ["色", "#ffffffff"]},
	"custom_trail": {"color": ["色", "#ffffffff"]},
	"custom_sector": {"color": ["色", "#ffffffff"]},
	"custom_polygon": {"color": ["色", "#ffffffff"]},
	"custom_flare": {"color": ["光芒色", "#9999ffff"]},
	"custom_water": {"color": ["色", "#005ab4ff"]},
}

const OPTIONS := {
	"custom_wave": {"ファイル": "", "波形のプリセット": "", "スペクトラム表示": false, "ミラー表示": false},
	"custom_counter": {"表示形式": "標準", "フォント名": "MS UI Gothic", "装飾タイプ": "標準文字"},
	"custom_lens": {"形状": "円", "光輪ｽｸﾘｰﾝ合成": false},
	"custom_stars": {"形状": "円"},
	"custom_snow": {"形状": "円", "単一オブジェクト化": false},
	"custom_rain": {"単一オブジェクト化": false},
	"custom_debris": {"形状": "球形", "ランダム色": false},
	"custom_trail": {"先端図形": "三角形"},
	"custom_polygon": {"座標": "0,-150,130,75,-130,75", "簡易塗り潰し": false},
}

const CHOICES := {
	"custom_counter/表示形式": ["標準", "桁揃え(2桁)", "桁揃え(3桁)", "桁揃え(4桁)", "時間(分秒)", "時間(分秒ミリ)", "時間(時分秒)", "時間(時分秒ミリ)"],
	"custom_counter/装飾タイプ": ["標準文字", "影付き文字", "影付き文字(薄)", "縁取り文字", "縁取り文字(細)", "縁取り文字(太)", "縁取り文字(角)"],
	"custom_debris/形状": ["球形", "三角形", "四角形", "星型", "破片", "立方体", "ひし形"],
}
