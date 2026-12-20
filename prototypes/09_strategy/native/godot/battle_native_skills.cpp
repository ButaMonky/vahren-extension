// つなぎ役：効果（状態）の定義・対象選び・召喚・HP の増減など、技まわりの命令を C++ へ渡す。
// 全体の地図：docs/battle-code-map.md
#include "battle_native.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>
#include <limits>

using namespace godot;

// 辞書の値を整数の並びに直す（PackedInt32Array か整数の Array）。
static std::vector<int> dict_ints(const Variant &value) {
	std::vector<int> out;
	if (value.get_type() == Variant::PACKED_INT32_ARRAY) {
		const PackedInt32Array ids = value;
		for (int64_t i = 0; i < ids.size(); i++) out.push_back(ids[i]);
	} else if (value.get_type() == Variant::ARRAY) {
		const Array ids = value;
		for (int64_t i = 0; i < ids.size(); i++) {
			// 整数で、int に収まるものだけ受ける。それ以外は「誰も当てはまらない」印 -2 にする。
			const Variant &v = ids[i];
			const int64_t n = v.get_type() == Variant::INT ? (int64_t)v : INT64_MIN;
			out.push_back(n >= INT32_MIN && n <= INT32_MAX ? (int)n : -2);
		}
	}
	return out;
}

// GDScript が番号に直した対象選びの辞書を、C++ の形に読む。roles は印の和か役割の番号の配列。
static vx::TargetSpec target_spec_from(const Dictionary &d) {
	vx::TargetSpec spec;
	spec.base = (int)d.get("base", spec.base);
	spec.base_ref = (int)d.get("base_ref", d.get("base_person", d.get("base_mark", spec.base_ref)));
	spec.shape = (int)d.get("shape", spec.shape);
	spec.area = (int)d.get("area", spec.area);
	spec.radius = (float)(double)d.get("radius", spec.radius);
	spec.angle = (float)(double)d.get("angle", spec.angle);
	spec.length = (float)(double)d.get("length", spec.length);
	spec.width = (float)(double)d.get("width", spec.width);
	spec.side = (int)d.get("side", spec.side);
	if (d.has("roles")) {
		const Variant roles = d["roles"];
		if (roles.get_type() == Variant::INT) {
			spec.roles = (int)roles;
		} else {
			spec.roles = 0;
			for (int role : dict_ints(roles)) if (role > 0) spec.roles |= role;
		}
	}
	spec.include_self = (bool)d.get("include_self", spec.include_self);
	spec.skip_affected = (bool)d.get("skip_affected", spec.skip_affected);
	spec.persons = dict_ints(d.get("persons", Variant()));
	spec.types = dict_ints(d.get("unit_types", d.get("types", Variant())));
	spec.origins = dict_ints(d.get("origins", Variant()));
	spec.same_origin_of = (int)d.get("same_origin_of", spec.same_origin_of);
	spec.in_area = (int)d.get("in_area", spec.in_area);
	spec.with_status = (int)d.get("with_status", spec.with_status);
	spec.without_status = (int)d.get("without_status", spec.without_status);
	spec.hp_below = (float)(double)d.get("hp_below", spec.hp_below);
	spec.pick = (int)d.get("pick", spec.pick);
	spec.count = (int)d.get("count", spec.count);
	return spec;
}

int BattleNative::add_target_mark(int shape, Vector2 a, Vector2 b) {
	vx::TargetMark mark;
	mark.shape = shape;
	mark.point = vx::Vec2(a.x, a.y);
	if (!std::isfinite(a.x) || !std::isfinite(a.y) || !std::isfinite(b.x) || !std::isfinite(b.y)) return -1;
	if (std::fabs(a.x) > 1.0e6f || std::fabs(a.y) > 1.0e6f || std::fabs(b.x) > 1.0e6f || std::fabs(b.y) > 1.0e6f) return -1;
	if (shape == 1) {
		mark.x0 = (int)std::floor(a.x);
		mark.y0 = (int)std::floor(a.y);
		mark.x1 = (int)std::floor(b.x);
		mark.y1 = (int)std::floor(b.y);
	}
	return battle.add_target_mark(mark);
}

bool BattleNative::set_unit_type_target(int type, const Dictionary &spec) {
	return battle.set_unit_type_target(type, target_spec_from(spec));
}

bool BattleNative::set_unit_type_ally_buff(int type, int effect, int stacks, bool cast_when_missing, double first_delay) {
	vx::AllyBuffDef def;
	def.enabled = true;
	def.effect = effect;
	def.stacks = stacks;
	def.cast_when_missing = cast_when_missing;
	def.first_delay = (float)first_delay;
	return battle.set_unit_type_ally_buff(type, def);
}

bool BattleNative::set_unit_person(int unit, int person) {
	return battle.set_unit_person(unit, person);
}

PackedInt32Array BattleNative::select_units(int caster, const Dictionary &spec) {
	PackedInt32Array result;
	for (int id : battle.select_for_script(caster, target_spec_from(spec))) result.append(id);
	return result;
}

// 指定した秒数を最も近い戦闘の刻みに丸め、下限を守る。
static int sec_to_ticks(double sec, int rate, int lo) {
	int t = (int)std::llround(sec * (double)rate);
	return t < lo ? lo : t;
}

int BattleNative::add_effect_def(const Dictionary &d) {
	vx::EffectDef e;
	String st = d.get("stack", "refresh");
	e.stack = st == "add" ? 0 : (st == "max" ? 1 : 2);
	e.max_stacks = MAX(1, (int)d.get("max_stacks", 1));
	int rate = battle.tick_rate();
	double dur = (double)d.get("duration_sec", 0.0);
	e.duration_ticks = dur <= 0.0 ? 0 : sec_to_ticks(dur, rate, 1);
	e.period_ticks = sec_to_ticks((double)d.get("period_sec", 1.0), rate, 1);
	e.hp_per_period = (float)(double)d.get("hp_per_period", 0.0);
	e.speed_mul = (float)(double)d.get("speed_mul", 1.0);
	e.atk_mul = (float)(double)d.get("atk_mul", 1.0);
	e.cooldown_mul = (float)(double)d.get("cooldown_mul", 1.0);
	e.def_add = (float)(double)d.get("def_add", 0.0);
	e.range_add = (float)(double)d.get("range_add", 0.0);
	e.fly_immune = (bool)d.get("fly_immune", false);
	e.resist = (int)d.get("resist", -1);
	e.endure = (bool)d.get("endure", false);   // 踏みとどまる（合図 HA）
	e.untargetable = (bool)d.get("untargetable", false);   // 狙われない（召喚 SA）
	e.stun = (bool)d.get("stun", false);          // 動けない状態（麻痺・石化と同じ）
	e.silence = (bool)d.get("silence", false);    // 魔力を使う技が撃てない状態（沈黙と同じ）
	e.confuse = (bool)d.get("confuse", false);    // 味方を殴る状態（混乱と同じ）
	return battle.add_effect_def(e);
}

void BattleNative::apply_effect(int unit, int def, int stacks, bool permanent) {
	battle.apply_effect(unit, def, stacks, permanent);
}

bool BattleNative::set_effect_def_endure(int def, bool on) {
	return battle.set_effect_def_endure(def, on);
}

bool BattleNative::set_effect_def_untargetable(int def, bool on) {
	return battle.set_effect_def_untargetable(def, on);
}

// 召喚 SA：{ "squad": 部隊番号（失敗 -1）, "units": 出た番号 }
Dictionary BattleNative::summon_units(int source, const PackedInt32Array &types, Vector2 center, bool join, int team) {
	std::vector<int> list;
	list.reserve(types.size());
	for (int i = 0; i < types.size(); i++) list.push_back(types[i]);
	std::vector<int> out;
	const int squad = battle.summon_units(source, list, vx::Vec2(center.x, center.y), join, team, out);
	PackedInt32Array ids;
	for (int id : out) ids.append(id);
	Dictionary result;
	result["squad"] = squad;
	result["units"] = ids;
	return result;
}

bool BattleNative::dismiss_unit(int unit) { return battle.dismiss_unit(unit); }

bool BattleNative::set_unit_origin(int unit, int origin) { return battle.set_unit_origin(unit, origin); }

bool BattleNative::set_squad_leash(int squad, int unit, double radius) { return battle.set_squad_leash(squad, unit, (float)radius); }

bool BattleNative::set_squad_cpu_always(int squad, bool on) { return battle.set_squad_cpu_always(squad, on); }

int BattleNative::rng_index(int count) { return battle.rng_index(count); }

bool BattleNative::remove_effect(int unit, int def) {
	return battle.remove_effect(unit, def);
}

bool BattleNative::set_unit_skill_sealed(int unit, bool sealed) {
	return battle.set_unit_skill_sealed(unit, sealed);
}

double BattleNative::adjust_unit_hp(int unit, double delta) {
	// float に収まらない量は変換せずに捨てる（非有限も同じ）。
	if (!std::isfinite(delta) || std::abs(delta) > (double)std::numeric_limits<float>::max()) return 0.0;
	return battle.adjust_hp(unit, (float)delta);
}
