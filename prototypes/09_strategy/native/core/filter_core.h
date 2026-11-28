#pragma once
#include "erosion_core.h"

namespace height_filter {
enum class Kind { Gaussian, Selective, Median, Unsharp, Noise, Edges };
inline std::vector<float> apply(const float *in,int w,int h,Kind kind,int radius,float threshold,float amount,uint32_t seed) {
	std::vector<float> out(in,in+w*h), samples, weights;
	const int r=std::clamp(radius,1,24);
	const float variance=std::max(.25f,float(r*r)*.25f);
	for (int dy=-r;dy<=r;++dy) for (int dx=-r;dx<=r;++dx)
		weights.push_back(std::exp(-float(dx*dx+dy*dy)/(2*variance)));
	Random rng{seed};
	for (int y=0;y<h;++y) for(int x=0;x<w;++x) {
		int i=y*w+x;
		if (kind==Kind::Noise) {out[i]=std::clamp(in[i]+amount*(2*rng.unit()-1),0.f,255.f);continue;}
		if (kind==Kind::Edges) {
			float delta=0;
			for(int j:{x?i-1:i,x+1<w?i+1:i,y?i-w:i,y+1<h?i+w:i}) delta=std::max(delta,std::abs(in[j]-in[i]));
			out[i]=delta>threshold?1.f:0.f;
			continue;
		}
		samples.clear();float total=0, norm=0;int k=0;
		for(int dy=-r;dy<=r;++dy) for(int dx=-r;dx<=r;++dx,++k) {
			float v=in[std::clamp(y+dy,0,h-1)*w+std::clamp(x+dx,0,w-1)];
			if (kind==Kind::Median) {samples.push_back(v);continue;}
			if (kind==Kind::Selective && std::abs(v-in[i])>threshold) continue;
			total+=v*weights[k];norm+=weights[k];
		}
		if (kind==Kind::Median) {
			auto mid=samples.begin()+samples.size()/2;
			std::nth_element(samples.begin(),mid,samples.end());out[i]=*mid;
		} else {
			float smooth=total/norm;
			out[i]=kind==Kind::Unsharp ? (std::abs(in[i]-smooth)>=threshold?std::clamp(in[i]+amount*(in[i]-smooth),0.f,255.f):in[i]) : smooth;
		}
	}
	return out;
}
}
