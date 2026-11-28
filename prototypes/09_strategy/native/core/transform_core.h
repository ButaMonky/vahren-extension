// 四点間の射影行列を求め、出力マスの中心を元のレイヤーへ戻す。
#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <utility>

namespace transform_core {
struct Point { double x, y; };
using Quad=std::array<Point,4>;
struct Projection {
	std::array<double,9> m{};
	bool solve(const Quad &from,const Quad &to) {
		double a[8][9]{};
		for(int k=0;k<4;++k) {
			const auto [x,y]=from[k];
			for(int axis=0;axis<2;++axis) {
				auto &row=a[2*k+axis];
				const double value=axis?to[k].y:to[k].x;
				row[axis*3]=x; row[axis*3+1]=y; row[axis*3+2]=1;
				row[6]=-x*value;row[7]=-y*value;row[8]=value;
			}
		}
		for(int k=0;k<8;++k) {
			int pivot=k;
			for(int j=k+1;j<8;++j) if(std::abs(a[j][k])>std::abs(a[pivot][k])) pivot=j;
			if(std::abs(a[pivot][k])<1e-10) return false;
			if(pivot!=k) for(int i=k;i<9;++i) std::swap(a[pivot][i],a[k][i]);
			const double v=a[k][k];
			for(int i=k;i<9;++i) a[k][i]/=v;
			for(int j=0;j<8;++j) if(j!=k) {
				const double f=a[j][k];
				for(int i=k;i<9;++i) a[j][i]-=f*a[k][i];
			}
		}
		for(int i=0;i<8;++i) m[i]=a[i][8];
		m[8]=1; return true;
	}
	bool apply(Point input,Point &out) const {
		const double z=m[6]*input.x+m[7]*input.y+1;
		if(std::abs(z)<1e-9) return false;
		out={(m[0]*input.x+m[1]*input.y+m[2])/z,(m[3]*input.x+m[4]*input.y+m[5])/z};
		return std::isfinite(out.x)&&std::isfinite(out.y);
	}
};
inline double cubic(double a,double b,double c,double d,double t) {
	return b+0.5*t*(c-a+t*(2*a-5*b+4*c-d+t*(3*(b-c)+d-a)));
}
inline double sample(const float *src,int width,int height,double x,double y,int method) {
	auto at=[&](int i,int j){return src[std::clamp(j,0,height-1)*width+std::clamp(i,0,width-1)];};
	if(method==0) return at(int(std::floor(x+0.5)),int(std::floor(y+0.5)));
	const int i=int(std::floor(x)),j=int(std::floor(y));
	const double u=x-i,v=y-j;
	if(method==1) return (1-v)*((1-u)*at(i,j)+u*at(i+1,j))+v*((1-u)*at(i,j+1)+u*at(i+1,j+1));
	double rows[4];
	for(int k=0;k<4;++k) rows[k]=cubic(at(i-1,j+k-1),at(i,j+k-1),at(i+1,j+k-1),at(i+2,j+k-1),u);
	return cubic(rows[0],rows[1],rows[2],rows[3],v);
}
}
