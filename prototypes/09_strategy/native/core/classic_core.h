// 原作式の技（kind "classic"、#1493 段階2）の弾の C++。仕様：docs/codex/tasks/CLASSIC-SKILL.md §2。
// 原作の単位（px・1秒100コマ）のまま動かす。Ex の刻み（1秒30回）との換算は呼ぶ側（Battle）が
// 「累計秒 × 100 の切り捨て」まで step_frame を呼んで合わせる。
// このファイルは battle_core.h の中（Vec2・Rng・VtStats の後）から読み込む。単体では読み込まない。
#pragma once

#include <array>
#include <cstdint>
#include <vector>

namespace vx {

enum ClassicFunc { CLASSIC_SWORD = 1, CLASSIC_MISSILE = 2, CLASSIC_HEAL = 3, CLASSIC_SUMMON = 4, CLASSIC_STATUS = 5 };

// 次の部品の一覧（部品を指す欄）。番号は ClassicBook::parts の添字。
enum ClassicNextList { CLASSIC_NEXT = 0, CLASSIC_NEXT2, CLASSIC_NEXT3, CLASSIC_NEXT4, CLASSIC_PAIR_NEXT, CLASSIC_JUST_NEXT,
		CLASSIC_NEXT_LISTS };

// 部品1つ（原作の skill 1つ分）。数値は原作の単位のまま。
struct ClassicPart {
	int func = CLASSIC_MISSILE;
	VtStats vt;                    // str_type・str_pct・str_ratio・attr だけ使う（ダメージの式は Battle 側）
	bool has_str = false;          // str を書いたか（書いていなければダメージなし）
	int damage = 0;                // 当たりを調べ始めるコマ。−1＝当たるがダメージなし、−2 以下＝調べない
	float range = 0;               // 進める距離 px（0 以下＝制限なし）
	float range_min = 0, check = 0;
	float speed = 0;               // 1コマに進む px（負は後ろ向き）
	float w = 32, h = 32;          // 当たりの四角 px
	int time = -1;                 // 経過がこれを超えたら終わり（負＝制限なし）
	float homing = 0;              // 1コマに向きを変えられる角度（度）。0＝まっすぐ
	bool bom = false, onehit = false;
	bool allfunc = false;          // 回復（heal）：範囲の傷ついた味方全員に効く（段階3）
	float random_space_min = 0;    // 回復の allfunc：これより近い味方には効かない（px）
	int hard = 0;                  // 0＝貫かない、n＝n コマごとに当たり直す
	int wait_time = 0;
	bool next_first = false, next_last = false, next_order = false;
	int next_interval = 0;
	int rush = 1, rush_interval = 0;
	float rush_degree = 0, rush_random_degree = 0;
	float start_degree = 0, start_random_degree = 0;
	float mp = 0;
	int delay = 0, gun_delay = 0;
	std::array<std::vector<int>, CLASSIC_NEXT_LISTS> next;
};

// 技1つ（入口の部品と、発動の条件に使う値）。
struct ClassicSkillDef {
	int entry = -1;                // ClassicBook::parts の添字
};

// Lua の shot{...} で作った部品の組（#1496）。key は部品の組を並べた文字（同じ組は2回足さない）。
// 部品は ClassicBook::parts の first から count 個。登録した部品の後ろに、作った順に並ぶ。
struct ClassicLuaGraph {
	std::vector<uint8_t> key;
	int first = 0, count = 0;
};

// 全部の技の部品をまとめた表（技どうしの参照「技ID#部品名」は読み込み時に添字へ直してある）。
struct ClassicBook {
	std::vector<ClassicPart> parts;
	std::vector<ClassicSkillDef> skills;
};

// 動いている弾1つ。
struct ClassicShot {
	int id = 0;                    // 作られた順の番号（更新の順）
	int part = -1, skill = -1, owner = -1, team = 0, target = -1;
	int cast = 0;                  // 同じ発動から出た弾の組の番号（弾の数の上限に使う）
	Vec2 pos, dir{1, 0};           // pos は px、dir は長さ1
	float travel = 0;              // 進んだ距離 px
	float w = 32, h = 32;
	int wait = 0;                  // 残りの待ち（wait_time、rush_interval）
	int frame = 0;                 // 待ちの後に数えるコマ（原作 +0x180）
	int order_cursor = 0;          // next_order で次に出す番号
	bool done = false;
};

// 世界とのつなぎ（Battle が実装する）。位置は px。
class ClassicWorld {
public:
	virtual ~ClassicWorld() = default;
	virtual bool unit_alive(int unit) const = 0;
	virtual Vec2 unit_center_px(int unit) const = 0;
	// 四角（中心 c、幅 w、高さ h）に重なる、team の敵。並びは番号の順。first なら最初の1体だけ。
	virtual void units_in_rect(int team, Vec2 c, float w, float h, bool first, std::vector<int> &out) const = 0;
	virtual void hit(const ClassicShot &shot, const ClassicPart &part, int victim) = 0;
	virtual float rand01() = 0;
};

// 弾の係。1コマずつ進める。
class ClassicRunner {
public:
	static constexpr int SHOTS_PER_CAST_MAX = 512;   // 部品の輪で増え続けないための上限
	static constexpr int SHOTS_MAX = 4096;

	std::vector<ClassicShot> shots;
	std::vector<ClassicShot> pending;   // このコマに作られた弾（コマの終わりに shots へ入れる）
	int next_id = 1, next_cast = 1;
	std::vector<int> cast_counts;  // cast 番号ごとの今までの弾の数（cast − first_cast で引く）
	int first_cast = 1;
	int64_t frame_count = 0;       // 今までに進めたコマの数
	bool in_frame = false;         // step_frame の途中（新しい弾は pending へ）

	void clear();
	// 技の入口を出す。origin・aim は px。target は狙う相手（−1 可）。出した弾の数を返す。
	int cast(const ClassicBook &book, int skill, int owner, int team, Vec2 origin, Vec2 aim, int target, ClassicWorld &world);
	// 部品を直接出す（Lua の fire、#1496）。skill は −1 でよい。出した弾の数を返す。
	int cast_part(const ClassicBook &book, int part, int skill, int owner, int team, Vec2 origin, Vec2 aim, int target,
			ClassicWorld &world);
	void step_frame(const ClassicBook &book, ClassicWorld &world);
	// 弾を出さずに効いた部品（回復など、段階3）の「次の部品」を、at（px）から出す。出した弾の数を返す。
	int follow(const ClassicBook &book, int part, int skill, int owner, int team, Vec2 at, Vec2 dir, int target,
			ClassicWorld &world);

private:
	int spawn_part(const ClassicBook &book, int part, int skill, int owner, int team, int cast_id, Vec2 origin,
			Vec2 aim, int target, float extra_degree, int extra_wait, ClassicWorld &world);
	void spawn_next(const ClassicBook &book, ClassicShot &from, Vec2 at, ClassicWorld &world);
	bool cast_full(int cast_id) const;
	void count_cast(int cast_id);
	void resolve_hits(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world);
	void finish(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world);
};

}  // namespace vx
