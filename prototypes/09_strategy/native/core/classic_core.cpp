// 原作式の技の弾（#1493 段階2）。仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.2、
// 解析資料 REF_SIMPLE_BATTLE_ENGINE §11（飛び道具の1反復）。
#include "battle_core.h"

#include <algorithm>
#include <cmath>

namespace vx {

namespace {

constexpr float DEG = 3.14159265358979323846f / 180.0f;

Vec2 rotate(Vec2 v, float degree) {
	const float c = std::cos(degree * DEG), s = std::sin(degree * DEG);
	return Vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

float signed_angle(Vec2 a, Vec2 b) {
	return std::atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y) / DEG;
}

float spread(ClassicWorld &world, float r) {
	return r > 0.0f ? (world.rand01() * 2.0f - 1.0f) * r : 0.0f;
}

}  // namespace

void ClassicRunner::clear() {
	shots.clear();
	pending.clear();
	cast_counts.clear();
	next_id = 1;
	next_cast = 1;
	first_cast = 1;
	frame_count = 0;
}

bool ClassicRunner::cast_full(int cast_id) const {
	const int i = cast_id - first_cast;
	return i >= 0 && i < (int)cast_counts.size() && cast_counts[i] >= SHOTS_PER_CAST_MAX;
}

void ClassicRunner::count_cast(int cast_id) {
	const int i = cast_id - first_cast;
	if (i >= 0 && i < (int)cast_counts.size()) cast_counts[i]++;
}

int ClassicRunner::cast(const ClassicBook &book, int skill, int owner, int team, Vec2 origin, Vec2 aim, int target,
		ClassicWorld &world) {
	if (skill < 0 || skill >= (int)book.skills.size()) return 0;
	return cast_part(book, book.skills[skill].entry, skill, owner, team, origin, aim, target, world);
}

int ClassicRunner::cast_part(const ClassicBook &book, int entry, int skill, int owner, int team, Vec2 origin, Vec2 aim,
		int target, ClassicWorld &world) {
	if (entry < 0 || entry >= (int)book.parts.size()) return 0;
	// 弾の無い発動の組は前から捨てる（番号を詰めずに first_cast を進める）。
	while (!cast_counts.empty() && first_cast < next_cast - 64) {
		cast_counts.erase(cast_counts.begin());
		first_cast++;
	}
	const int cast_id = next_cast++;
	cast_counts.push_back(0);
	return spawn_part(book, entry, skill, owner, team, cast_id, origin, aim, target, 0.0f, 0, world);
}

// 部品を rush 回出す。新しい弾は pending に積み、今のコマの更新が終わってから動く一覧に入れる
// （原作の「新しい飛び道具の一覧」と同じ。更新の途中で一覧を変えない）。
int ClassicRunner::spawn_part(const ClassicBook &book, int part_index, int skill, int owner, int team, int cast_id,
		Vec2 origin, Vec2 aim, int target, float extra_degree, int extra_wait, ClassicWorld &world) {
	if (part_index < 0 || part_index >= (int)book.parts.size()) return 0;
	const ClassicPart &part = book.parts[part_index];
	Vec2 base = aim - origin;
	base = base.length_sq() > 1e-6f ? base.normalized() : Vec2(1, 0);
	const int rush = std::max(1, part.rush);
	int made = 0;
	for (int i = 0; i < rush; i++) {
		if (cast_full(cast_id) || (int)(shots.size() + pending.size()) >= SHOTS_MAX) break;
		// 角度：start_degree（＋乱数）に、rush の何発目かで rush_degree ずつずらす（真ん中を 0 にそろえる。仮）。
		float degree = extra_degree + part.start_degree + spread(world, part.start_random_degree);
		degree += part.rush_degree * ((float)i - (float)(rush - 1) * 0.5f) + spread(world, part.rush_random_degree);
		ClassicShot s;
		s.id = next_id++;
		s.part = part_index;
		s.skill = skill;
		s.owner = owner;
		s.team = team;
		s.target = target;
		s.cast = cast_id;
		s.pos = origin;
		s.dir = rotate(base, degree);
		s.w = part.w;
		s.h = part.h;
		s.wait = extra_wait + std::max(0, part.wait_time) + std::max(0, part.rush_interval) * i;
		(in_frame ? pending : shots).push_back(s);
		count_cast(cast_id);
		made++;
	}
	return made;
}

// 次の部品を出す（next〜next4。next_order なら一覧から1つずつ順に、そうでなければ全部。仮：§2.2）。
// pair_next・just_next は段階2ではまだ出さない（読み込みと参照の確認だけ）。
int ClassicRunner::follow(const ClassicBook &book, int part, int skill, int owner, int team, Vec2 at, Vec2 dir,
		int target, ClassicWorld &world) {
	if (part < 0 || part >= (int)book.parts.size()) return 0;
	while (!cast_counts.empty() && first_cast < next_cast - 64) {
		cast_counts.erase(cast_counts.begin());
		first_cast++;
	}
	ClassicShot from;
	from.part = part;
	from.skill = skill;
	from.owner = owner;
	from.team = team;
	from.target = target;
	from.cast = next_cast++;
	cast_counts.push_back(0);
	from.pos = at;
	from.dir = dir.length_sq() > 1e-6f ? dir.normalized() : Vec2(1, 0);
	const size_t before = shots.size() + pending.size();
	spawn_next(book, from, at, world);
	return (int)(shots.size() + pending.size() - before);
}

void ClassicRunner::spawn_next(const ClassicBook &book, ClassicShot &from, Vec2 at, ClassicWorld &world) {
	const ClassicPart &part = book.parts[from.part];
	const Vec2 aim = at + from.dir;
	for (int list = CLASSIC_NEXT; list <= CLASSIC_NEXT4; list++) {
		const std::vector<int> &names = part.next[list];
		if (names.empty()) continue;
		if (part.next_order) {
			const int pick = names[from.order_cursor % (int)names.size()];
			spawn_part(book, pick, from.skill, from.owner, from.team, from.cast, at, aim, from.target, 0.0f, 0, world);
		} else {
			for (int pick : names) {
				spawn_part(book, pick, from.skill, from.owner, from.team, from.cast, at, aim, from.target, 0.0f, 0, world);
			}
		}
	}
	if (part.next_order) from.order_cursor++;
}

void ClassicRunner::finish(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world) {
	if (shot.done) return;
	shot.done = true;
	if (book.parts[shot.part].next_last) spawn_next(book, shot, shot.pos, world);
}

// 当たり（§2.2 の「当たり」）。bom なら範囲の全員、でなければ最初の1体。
void ClassicRunner::resolve_hits(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world) {
	const ClassicPart &part = book.parts[shot.part];
	std::vector<int> victims;
	world.units_in_rect(shot.team, shot.pos, shot.w, shot.h, !part.bom, victims);
	bool struck = false;
	for (int victim : victims) {
		if (!world.unit_alive(victim)) continue;
		struck = true;
		// 1回の当たり（原作 0x54DAE0）。bom は範囲の全員にこれを行う。
		if (part.damage >= 0 && part.has_str) world.hit(shot, part, victim);
		if (part.next_interval == 0 && !part.next_first && !part.next_last) {
			spawn_next(book, shot, world.unit_alive(victim) ? world.unit_center_px(victim) : shot.pos, world);
		}
	}
	// onehit、または hard 0（貫かない）なら終わり。next_last は「終わるとき」なので、当たって消えるときも出す。
	if (struck && (part.onehit || part.hard == 0)) finish(book, shot, world);
}

void ClassicRunner::step_frame(const ClassicBook &book, ClassicWorld &world) {
	frame_count++;
	in_frame = true;
	for (ClassicShot &shot : shots) {
		if (shot.done) continue;
		if (shot.wait > 0) {
			shot.wait--;
			continue;
		}
		const ClassicPart &part = book.parts[shot.part];
		const int f = shot.frame;   // このコマの前の経過（原作 +0x180）
		// 近接（sword）：最初のコマに狙う相手へ1回当てて終わる（§2.1。隣にいるかは発動の側で確かめる）。
		if (part.func == CLASSIC_SWORD) {
			if (shot.target >= 0 && world.unit_alive(shot.target)) {
				if (part.damage >= 0 && part.has_str) world.hit(shot, part, shot.target);
				spawn_next(book, shot, world.unit_alive(shot.target) ? world.unit_center_px(shot.target) : shot.pos, world);
			}
			shot.done = true;
			continue;
		}
		if (part.next_first && f == 0) spawn_next(book, shot, shot.pos, world);
		// 動く。homing は1コマに向きを変えられる角度。
		if (part.homing > 0.0f && shot.target >= 0 && world.unit_alive(shot.target)) {
			const Vec2 to = world.unit_center_px(shot.target) - shot.pos;
			if (to.length_sq() > 1e-6f) {
				const float turn = std::clamp(signed_angle(shot.dir, to), -part.homing, part.homing);
				shot.dir = rotate(shot.dir, turn).normalized();
			}
		}
		shot.pos = shot.pos + shot.dir * part.speed;
		shot.travel += std::fabs(part.speed);
		shot.frame++;
		// 終わり：経過が time を超えた、または進んだ距離が range 以上。
		if ((part.time >= 0 && shot.frame > part.time) || (part.range > 0.0f && std::floor(shot.travel) >= part.range)) {
			finish(book, shot, world);
			continue;
		}
		if (part.next_interval > 0 && f % part.next_interval == 0) spawn_next(book, shot, shot.pos, world);
		// 当たりを調べるコマか。
		if (part.damage < -1) continue;
		bool check;
		if (part.speed != 0.0f) {
			check = f >= part.damage && (part.hard == 0 || f % part.hard == 0);
		} else {
			check = part.hard != 0 ? f % part.hard == 0 : shot.frame == part.damage + 1;
		}
		if (check) resolve_hits(book, shot, world);
	}
	// 終わった弾を消し、新しい弾を入れる（どちらも作られた順のまま）。
	shots.erase(std::remove_if(shots.begin(), shots.end(), [](const ClassicShot &s) { return s.done; }), shots.end());
	shots.insert(shots.end(), pending.begin(), pending.end());
	pending.clear();
	in_frame = false;
}

}  // namespace vx
