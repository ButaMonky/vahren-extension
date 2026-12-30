# 編成画面の環境指定。未指定なら地図や台本の初期値を優先する。
extends HFlowContainer
const WEATHER := preload("res://scripts/weather_catalog.gd").OPTIONS
const HOURS := {"":"地図の設定","morning":"朝","day":"昼","evening":"夕方","night":"夜"}
var weather := OptionButton.new()
var hour := OptionButton.new()
var density := HSlider.new()
var amount := Label.new()

# 分類を区切り、保存には表示順でなくIDを使う。
func _pick(title: String, menu: OptionButton, items: Dictionary) -> void:
	var label := Label.new()
	label.text = title
	add_child(label)
	for key in items:
		if menu==weather:
			var section: String = {"clear":"通常","drizzle":"降雨","powder_snow":"降雪","mist":"大気","wind":"強風","ash":"特殊環境","mana":"幻想"}.get(key,"")
			if section!="": menu.add_separator(section)
		menu.add_item(items[key])
		menu.set_item_metadata(menu.item_count-1,key)
	add_child(menu)

# 編成の幅に合わせて自動で折り返す。
func _init() -> void:
	add_theme_constant_override("h_separation",10)
	_pick("天候",weather,WEATHER)
	_pick("時刻",hour,HOURS)
	var label := Label.new()
	label.text = "霧の濃度"
	add_child(label)
	density.custom_minimum_size.x = 125
	density.max_value = 200
	density.step = 5
	density.tooltip_text = "霧・紅霧の濃さ。戦闘中に技で発生する霧にも適用"
	density.value_changed.connect(func(v: float) -> void: amount.text = "%d%%" % roundi(v))
	density.value = 100
	add_child(density)
	amount.custom_minimum_size.x = 53
	add_child(amount)

# 前回の編成条件を復元。
func restore(saved: Dictionary) -> void:
	for menu: OptionButton in [weather,hour]:
		for i in menu.item_count:
			var choice: String = saved.get("weather" if menu==weather else "initial_light","")
			if menu==weather and saved.has("weather") and choice=="": choice="none"
			if menu.get_item_metadata(i)==choice:
				menu.select(i)
				break
	density.value = float(saved.get("fog_density",1.0))*100

# 未選択時はシナリオの指定を維持する。
func apply_to(battle: Dictionary, saved: Dictionary) -> void:
	var env := {"fog_density":density.value/100.0}
	if weather.selected>0:
		var choice: String = weather.get_item_metadata(weather.selected)
		# 省略は地図を継承、空文字は地図の天候を解除する。
		env.weather = "" if choice=="none" else choice
	if hour.selected>0: env.initial_light = hour.get_item_metadata(hour.selected)
	saved.environment = env
	battle.merge(env,true)
