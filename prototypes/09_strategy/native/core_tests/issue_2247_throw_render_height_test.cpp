#include "battle_core.h"
#include <cassert>
#include <cmath>
#include <cstdio>
using namespace vx;
int main(){
 ClassicPart p; p.movetype=CLASSIC_MOVE_THROW; p.throw_max=160; p.speed=24;
 ClassicShot s;s.z=95;s.start={0,0};s.goal={320,0};s.pos={160,0};
 p.height=30;
 assert(classic_shot_render_height(p,s)==95);
 p.throw_half_ellipse_visual=true;
 assert(std::abs(classic_shot_render_height(p,s)-48)<0.001);
 assert(s.z==95&&s.pos.x==160&&s.landed==-1);
 p.height=-30;assert(classic_shot_render_height(p,s)==s.z);
 p.height=0;assert(classic_shot_render_height(p,s)==80);
 p.height=200;assert(classic_shot_render_height(p,s)==160);
 p.height=30; s.pos={80,0}; float left=classic_shot_render_height(p,s);
 s.pos={240,0};assert(classic_shot_render_height(p,s)==left);
 s.goal={-320,0};s.pos={-240,0};assert(classic_shot_render_height(p,s)==left);
 s.landed=4;assert(classic_shot_render_height(p,s)==s.z);s.landed=-1;
 s.plain=true;assert(classic_shot_render_height(p,s)==s.z);s.plain=false;
 s.summon_phase=1;assert(classic_shot_render_height(p,s)==s.z);s.summon_phase=0;
 p.follow=true;assert(classic_shot_render_height(p,s)==s.z);p.follow=false;
 p.movetype=CLASSIC_MOVE_ARC;assert(classic_shot_render_height(p,s)==s.z);
 p.movetype=CLASSIC_MOVE_DROP;assert(classic_shot_render_height(p,s)==s.z);
 p.movetype=CLASSIC_MOVE_THROW;p.speed=-24;assert(classic_shot_render_height(p,s)==s.z);p.speed=24;s.z=0;assert(classic_shot_render_height(p,s)==0);
 std::puts("throw render profile and guards OK");
}
