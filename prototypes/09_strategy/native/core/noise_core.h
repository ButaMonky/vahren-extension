// 地図座標を直接ハッシュするため、走査順・Godot の乱数状態に依存しない。
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <limits>

namespace height_noise {
enum Kind { Perlin, Fractal, Ridge, F1, F2, Difference, Warp };
struct Options {
	Kind kind;
	uint32_t seed;
	double scale, lacunarity, persistence, warp;
	int octaves;
};

inline uint32_t hash(int x, int y, uint32_t seed) {
	uint32_t n = seed ^ (uint32_t(x) * 0x9e3779b1u) ^ (uint32_t(y) * 0x85ebca77u);
	n ^= n >> 16;
	n *= 0x7feb352du;
	n ^= n >> 15;
	n *= 0x846ca68bu;
	return n ^ (n >> 16);
}
inline double lerp(double a,double b,double t) { return a+(b-a)*t; }
inline double fade(double t) { return t*t*t*(t*(t*6-15)+10); }
inline double gradient(int x,int y,uint32_t seed,double dx,double dy) {
	constexpr double d=0.7071067811865475;
	constexpr double vectors[][2]={{1,0},{-1,0},{0,1},{0,-1},{d,d},{d,-d},{-d,d},{-d,-d}};
	const auto &v=vectors[hash(x,y,seed)&7u];
	return dx*v[0]+dy*v[1];
}
inline double perlin(double x,double y,uint32_t seed) {
	const int a=int(std::floor(x)), b=int(std::floor(y));
	const double dx=x-a, dy=y-b;
	return lerp(lerp(gradient(a,b,seed,dx,dy),gradient(a+1,b,seed,dx-1,dy),fade(dx)),
	            lerp(gradient(a,b+1,seed,dx,dy-1),gradient(a+1,b+1,seed,dx-1,dy-1),fade(dx)),fade(dy));
}
inline double cell(double x,double y,uint32_t seed,Kind kind) {
	double first=std::numeric_limits<double>::max(), second=first;
	const int cx=int(std::floor(x)),cy=int(std::floor(y));
	for(int j=cy-2;j<=cy+2;++j) for(int i=cx-2;i<=cx+2;++i) {
		const double dx=i+hash(i,j,seed)/4294967296.0-x;
		const double dy=j+hash(i,j,seed+1)/4294967296.0-y;
		const double dist=dx*dx+dy*dy;
		if(dist<first) {second=first;first=dist;}
		else if(dist<second) second=dist;
	}
	first=std::sqrt(first);
	second=std::sqrt(second);
	return kind==F1?first:(kind==F2?second:second-first);
}
inline double sample(double x,double y,const Options &o) {
	x/=o.scale; y/=o.scale;
	if(o.kind==Warp) {
		const double dx=perlin(x+3.25,y-4.5,o.seed+23);
		const double dy=perlin(x-8.5,y+1.25,o.seed+71);
		x+=o.warp*dx; y+=o.warp*dy;
	}
	double sum=0,weight=1,weights=0;
	const int count=o.kind==Perlin?1:o.octaves;
	for(int i=0;i<count;++i) {
		const uint32_t seed=o.seed+uint32_t(i)*101u;
		double v;
		if(o.kind>=F1 && o.kind<=Difference) v=cell(x,y,seed,o.kind);
		else {
			const double n=perlin(x,y,seed);
			v=o.kind==Ridge?1.0-std::abs(n)*1.41421356:0.5+n*0.70710678;
		}
		sum+=std::clamp(v,0.0,1.0)*weight;
		weights+=weight;
		weight*=o.persistence;
		x*=o.lacunarity; y*=o.lacunarity;
	}
	return sum/weights;
}
}
