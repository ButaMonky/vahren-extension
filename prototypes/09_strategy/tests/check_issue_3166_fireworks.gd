# 双葉川大橋の花火。時刻、破壊、再開、同じメッシュの再利用を確認。
extends SceneTree
const Show = preload("res://scripts/festival_fireworks.gd")


func _initialize() -> void:
	var fx := Show.new()
	root.add_child(fx)
	fx.advance(3.0, 1.0)
	assert(fx._forms.is_empty())
	var tube := {"id":"fest_tubes_0","x":150,"y":128}
	fx.register_site(tube, Vector2(370, 440))
	fx.register_site({"id":"fest_tubes_0","x":155,"y":145},Vector2(290,500))
	fx.register_site({"id":"fest_launchrack_0","x":151,"y":151},Vector2(120,460))
	fx.register_site({"id":"fest_launchrack_0","x":156,"y":119},Vector2(690,450))
	assert(fx.sites.size() == 4 and not Show.placeholder("summer_rings_3"))
	fx.advance(0.25, 1.0)
	assert(fx._pool.size() == 1 and fx._wind > 0)
	var age: float = fx._pool[0].material.get_shader_parameter("age")
	fx.advance(0.0, -1.0)
	assert(fx._pool[0].material.get_shader_parameter("age") == age)
	tube.state = "broken"
	fx.advance(1.25, -1.0)
	assert(fx._wind < 0 and fx._pool[0].visible)
	fx.advance(4.25, -1.0)
	assert(not fx._pool.has(4) and not fx._pool[0].visible)
	tube.state = "normal"
	for i in 1000:
		fx.advance(0.05, 0.0)
	assert(fx._forms.size() == 6 and fx._pool.size() == Show.SCORE.size())
	assert(fx._pool[0].mesh == fx._pool[6].mesh)
	assert(Show.is_site(tube) and not Show.is_site({"id":"fest_tubes_0","x":2,"y":2}))
	var other := Show.new()
	root.add_child(other)
	other.register_site(tube, Vector2.ZERO)
	other.area = Rect2(5000,5000,100,100)
	other.advance(1.0,0.0)
	assert(other._forms.is_empty())
	tube.stopped = true
	other.area = Rect2(-500,-500,1000,1000)
	other.advance(0.0,0.0)
	assert(other._pool[0].visible)
	other.advance(25.0,0.0)
	assert(not other._pool[0].visible)
	other.free()
	print("FESTIVAL PASS ", fx._pool.size(), " / ", fx._forms.size())
	fx.free()
	quit()
