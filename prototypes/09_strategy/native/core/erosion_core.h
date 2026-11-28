#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>

namespace height_filter {
struct Random {
	uint32_t state;
	uint32_t next() { state = state * 1664525u + 1013904223u; return state; }
	float unit() { return float(next() >> 8) / 16777216.0f; }
};

struct Rain {
	float erosion=.25f, deposition=.25f, evaporation=.06f, inertia=.25f;
	int radius=1;
};

// 雨粒に土砂を保持する。境界・蒸発で止まった粒も最後の位置に土砂を返す。
inline void rain(float *h,int w,int height,int first,int count,uint32_t seed,const Rain &p) {
	for (int drop=first;drop<first+count;++drop) {
		Random rng{seed ^ (uint32_t(drop+1)*2654435761u)};
		int x=int(rng.unit()*w), y=int(rng.unit()*height), dx=0,dy=0;
		float sediment=0, water=1;
		for (int age=0;age<48 && water>.025f;++age) {
			const int i=y*w+x;
			int nx=x,ny=y;
			float best=0;
			for (int sy=-1;sy<=1;++sy) for (int sx=-1;sx<=1;++sx) {
				int tx=x+sx,ty=y+sy;
				if ((!sx&&!sy)||tx<0||ty<0||tx>=w||ty>=height) continue;
				float downhill=h[i]-h[ty*w+tx];
				if (downhill<=0) continue;
				float slope=downhill/(sx&&sy?1.414214f:1.f);
				float speed=slope*(1.f+p.inertia*float(sx*dx+sy*dy)*.4f);
				if (speed>best) {best=speed;nx=tx;ny=ty;}
			}
			if (nx==x && ny==y) break;
			float capacity=std::max(.1f,best*water);
			if (sediment>capacity) {
				float amount=(sediment-capacity)*p.deposition;
				h[i]+=amount; sediment-=amount;
			} else {
				float amount=std::min((capacity-sediment)*p.erosion, std::max(0.f,(h[i]-h[ny*w+nx])*.45f));
				const int r=std::clamp(p.radius,1,8)-1;
				float norm=0;
				for (int yy=std::max(0,y-r);yy<=std::min(height-1,y+r);++yy)
					for (int xx=std::max(0,x-r);xx<=std::min(w-1,x+r);++xx)
						norm+=std::max(0.f,1.f-float((xx-x)*(xx-x)+(yy-y)*(yy-y))/float((r+1)*(r+1)));
				for (int yy=std::max(0,y-r);yy<=std::min(height-1,y+r);++yy)
					for (int xx=std::max(0,x-r);xx<=std::min(w-1,x+r);++xx) {
						float weight=std::max(0.f,1.f-float((xx-x)*(xx-x)+(yy-y)*(yy-y))/float((r+1)*(r+1)));
						float cut=std::min(h[yy*w+xx],amount*weight/norm);
						h[yy*w+xx]-=cut;sediment+=cut;
					}
			}
			dx=nx-x;dy=ny-y;x=nx;y=ny;water*=1-p.evaporation;
		}
		h[y*w+x]+=sediment;
	}
}

inline void thermal(float *h,int w,int height,float talus,int steps) {
	for (int pass=0;pass<steps;++pass) {
		for (int y=0;y<height;++y) for(int x=0;x<w;++x) {
			const int i=y*w+x;
			for (int j : {x+1<w?i+1:i,y+1<height?i+w:i}) {
				float diff=h[i]-h[j];
				float moved=std::copysign(std::max(0.f,std::abs(diff)-talus)*.5f,diff);
				h[i]-=moved;h[j]+=moved;
			}
		}
	}
}
}
