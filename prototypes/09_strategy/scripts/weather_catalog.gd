# 番号は WeatherField の格子と空のシェーダーで共有。保存は文字列ID。
extends RefCounted
const IDS := ["clear", "rain", "storm", "snow", "fog", "mist", "wind", "light_cloud", "cloudy", "drizzle", "heavy_rain", "downpour", "thunderstorm", "powder_snow", "heavy_snow", "blizzard", "sleet", "dense_fog", "morning_fog", "gale", "sandstorm", "ash", "embers", "poison_fog", "miasma", "mana", "light_pillars", "aurora", "crimson_fog"]
const NAMES := {"clear": "晴れ", "light_cloud": "薄曇り", "cloudy": "曇り", "drizzle": "小雨", "rain": "雨", "heavy_rain": "大雨", "downpour": "豪雨", "thunderstorm": "雷雨", "storm": "嵐", "powder_snow": "粉雪", "snow": "雪", "heavy_snow": "大雪", "blizzard": "吹雪", "sleet": "みぞれ", "mist": "靄", "fog": "霧", "dense_fog": "濃霧", "morning_fog": "朝霧", "crimson_fog": "紅霧", "wind": "強風", "gale": "暴風", "sandstorm": "砂嵐", "ash": "火山灰", "embers": "火の粉", "poison_fog": "毒霧", "miasma": "瘴気", "mana": "魔力の粒子", "light_pillars": "光の柱", "aurora": "オーロラ"}
const OPTIONS := {"": "地図の設定", "none": "天気なし", "clear": "晴れ", "light_cloud": "薄曇り", "cloudy": "曇り", "drizzle": "小雨", "rain": "雨", "heavy_rain": "大雨", "downpour": "豪雨", "thunderstorm": "雷雨", "storm": "嵐", "powder_snow": "粉雪", "snow": "雪", "heavy_snow": "大雪", "blizzard": "吹雪", "sleet": "みぞれ", "mist": "靄", "fog": "霧", "dense_fog": "濃霧", "morning_fog": "朝霧", "crimson_fog": "紅霧", "wind": "強風", "gale": "暴風", "sandstorm": "砂嵐", "ash": "火山灰", "embers": "火の粉", "poison_fog": "毒霧", "miasma": "瘴気", "mana": "魔力の粒子", "light_pillars": "光の柱", "aurora": "オーロラ"}
const ACTIONS := {"keep": "変更なし", "clear": "晴れ", "light_cloud": "薄曇り", "cloudy": "曇り", "drizzle": "小雨", "rain": "雨", "heavy_rain": "大雨", "downpour": "豪雨", "thunderstorm": "雷雨", "storm": "嵐", "powder_snow": "粉雪", "snow": "雪", "heavy_snow": "大雪", "blizzard": "吹雪", "sleet": "みぞれ", "mist": "靄", "fog": "霧", "dense_fog": "濃霧", "morning_fog": "朝霧", "crimson_fog": "紅霧", "wind": "強風", "gale": "暴風", "sandstorm": "砂嵐", "ash": "火山灰", "embers": "火の粉", "poison_fog": "毒霧", "miasma": "瘴気", "mana": "魔力の粒子", "light_pillars": "光の柱", "aurora": "オーロラ"}
const FOG := {"mist":0.45,"fog":1.0,"dense_fog":1.65,"morning_fog":0.86,"poison_fog":1.0,"miasma":1.13,"crimson_fog":1.0}
const CLOUD := [0.,.72,1.,.68,1.,.45,0.,.3,.83,.48,.9,1.,1.,.45,.84,1.,.75,1.,.45,.38,1.,.94,.36,.72,.87,.12,.16,.35,1.]
const WIND := {"wind":.91,"storm":1.0,"gale":1.0,"sandstorm":1.0,"blizzard":1.0,"thunderstorm":.92,"downpour":.8,"heavy_rain":.62}
const PARTICLES := [1,2,3,6,9,10,11,12,13,14,15,16,19,20,21,22,23,24,25,26,27]
# 天気の強さから日射を遮る割合を得る。
static func cloud(sim) -> float:
	var id: String = sim.weather.kind
	var i := IDS.find(id)
	if i<0: return sim.weather.strength
	return CLOUD[i]*minf(1.,sim.fog_density if FOG.has(id) else 1.)*sim.weather.strength
