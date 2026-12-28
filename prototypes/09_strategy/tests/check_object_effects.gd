# 物に付ける粒の演出（object_effects.gd）：決まった値・プリセット・始まりのずれ・粒の作り方・子として戦場に出る。
extends SceneTree

const Effects := preload("res://scripts/object_effects.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const Children := preload("res://scripts/object_children.gd")
const Data := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var smoke := Effects.settings({"effect": "smoke"})
	_check(smoke.effect == "smoke" and is_equal_approx(float(smoke.size), 1.0) and is_equal_approx(float(smoke.rise), 13.0) and is_equal_approx(float(smoke.opacity), 0.55), "何も書かない煙はこれまでと同じ値")
	var factory := Effects.settings({"effect": "smoke", "preset": "chimney_factory", "opacity": 0.3})
	_check(is_equal_approx(float(factory.size), 2.2) and is_equal_approx(float(factory.opacity), 0.3) and (factory.wind as Vector2).x > 0.0, "プリセットに、書いた欄が勝つ")
	_check(Effects.settings({"preset": "steam"}).effect == "steam", "プリセットだけでも粒の種類が決まる")
	_check(Effects.settings({"effect": "smoke", "size": 99, "rise": -5}).size == 5.0 and Effects.settings({"effect": "smoke", "rise": -5}).rise == 0.0, "値は決まった範囲に収める")
	_check(Effects.settings({"effect": "nothing"}).effect == "smoke", "知らない種類は煙")
	var phases: Array = []
	for x in 6: phases.append(Effects.phase_of(float(x), 3.0))
	_check(phases.all(func(p: float) -> bool: return p >= 0.0 and p < 1.0) and phases.count(phases[0]) == 1, "始まりのずれは 0〜1 で、場所ごとに違う %s" % str(phases))
	_check(is_equal_approx(Effects.phase_of(2.0, 5.0), Effects.phase_of(2.0, 5.0)), "同じ場所なら毎回同じずれ")
	var holder := Node2D.new()
	root.add_child(holder)
	var made := Effects.build(holder, Vector2(100, 100), Effects.settings({"effect": "fire"}), 0.5)
	_check(made.size() == 2 and holder.get_child_count() == 2, "火と煙は粒を二つ作る")
	var pt: GPUParticles2D = made[1]
	_check(is_equal_approx(pt.preprocess, pt.lifetime * 0.5) and pt.emitting, "始まりのずれのぶん進めてから出す")
	var big: Array = Effects.build(holder, Vector2.ZERO, Effects.settings({"preset": "chimney_factory"}), 0.0)
	var small: Array = Effects.build(holder, Vector2.ZERO, Effects.settings({"preset": "chimney_small"}), 0.0)
	_check((big[0] as GPUParticles2D).amount > (small[0] as GPUParticles2D).amount, "大きな煙突は小さな煙突より粒が多い")
	var gm := (big[0] as GPUParticles2D).process_material as ParticleProcessMaterial
	_check(gm.gravity.x > 0.0 and gm.scale_max > 3.5, "風で横に流れ、粒が大きい")
	holder.queue_free()
	# 子として戦場に出る（プリセットだけの子・湯気の子）
	var data := Data.load_all()
	var defs: Dictionary = data.objects.duplicate()
	defs.test_bath = {"name": "湯船", "cells": [[0, 0]], "image": defs.tent_red.image, "foot": defs.tent_red.foot,
		"children": [{"preset": "steam", "dy": -0.2}, {"effect": "smoke", "preset": "chimney_small"}]}
	var raw := BattleMap.blank_dict(8, 8)
	raw.objects = [{"id": "test_bath", "x": 3, "y": 3}]
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	_check(map.child_effects.size() == 2 and map.child_effects[0]._effect == "steam", "プリセットだけの湯気の子も戦場に出る")
	_check(Children.visible(map.child_effects[0], 0.0), "湯気はいつも出る")
	print("物の粒の演出 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print("OK " if ok else "NG ", label)
