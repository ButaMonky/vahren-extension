// C++17, UTF-8. From 04_光の競演:
// g++ -std=c++17 -O2 -Wall -Wextra -pedantic fireworks_bake.cpp -o fireworks_bake.exe
// .\fireworks_bake.exe fireworks_data.gd
// One positional argument: destination .gd file. Fixed seeds, no image input.
// Screen axes: +x right, +y down. Radii include shell depth; do not normalize
// individual vectors. The caller animates expansion, gravity, trails and light.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <limits>
#include <random>
#include <stdexcept>
#include <vector>

namespace {
constexpr double tau = 6.283185307179586476925286766559;
struct V {
    double x, y;
    V operator+(V b) const {return {x+b.x,y+b.y};}
    V operator-(V b) const {return {x-b.x,y-b.y};}
    V operator*(double k) const {return {x*k,y*k};}
    double squared() const {return x*x+y*y;}
    V turn(double t) const {
        return {x*std::cos(t)-y*std::sin(t),x*std::sin(t)+y*std::cos(t)};
    }
};
V radial(double a,double r){return {r*std::cos(a),r*std::sin(a)};}
struct Star {V point; int group; double seed;};
std::mt19937 rng(0x383bc9u);
double unit(){return (double(rng()) + 0.5)/4294967296.0;}
double jitter(double range){return (2*unit()-1)*range;}
struct Burst {
    std::vector<Star> stars;
    double nearest2(V v) const {
        double d=std::numeric_limits<double>::max();
        for(const auto& s:stars) d=std::min(d,(v-s.point).squared());
        return d;
    }
    void put(V v,int group) {
        if(!std::isfinite(v.squared()) || v.squared()>1 || nearest2(v)<0.000025)
            throw std::runtime_error("outside unit disk or coincident stars");
        stars.push_back({v,group,0});
    }
    // Generate alternatives on a projected sphere. Preserve limb brightening
    // but reject stars which would cover the same pixel at normal size.
    template<class Sample> void sample(int n,int group,double gap,Sample generate){
        for(int i=0;i<n;i++){
            double best=-1;
            V p{};
            for(int j=0;j<32;j++){
                V v=generate(i);
                double d=nearest2(v);
                if(d>best){p=v;best=d;}
                if(d>=gap*gap) break;
            }
            put(p,group);
        }
    }
    void rim(int n,int g,double r,double variation,double phase=0) {
        sample(n,g,0.015,[=](int i){
            return radial(phase+tau*(i+jitter(.13))/n,r+jitter(variation));
        });
    }
    void shell(int n,int g,double radius,double depth,double variation,double gap){
        sample(n,g,gap,[=](int){
            const double z=depth*unit();
            return radial(tau*unit(),(radius+jitter(variation))*std::sqrt(1-z*z));
        });
    }
};

void chrysanthemum(Burst& b){
    // Multiple clean nested pistils, with a pronounced outer silhouette.
    b.rim(74,0,.970,.014);
    b.shell(57,0,.934,.73,.023,.070);
    b.rim(45,1,.553,.012,.12);
    b.shell(28,1,.502,.70,.017,.058);
    b.rim(22,2,.264,.015);
    b.shell(15,2,.199,.98,.014,.053);
    b.shell(15,3,.855,.995,.061,.065);
}
void star(Burst& b){
    b.rim(72,0,.970,.008);
    // Five pointed outline. Keep concave cutouts dark for legibility.
    std::array<V,10> corners;
    for(int i=0;i<10;i++) corners[i]=radial(tau*(i/10.0-.25),i%2?.318:.817);
    for(int i=0;i<10;i++){
        V a=corners[i],edge=corners[(i+1)%10]-a;
        b.sample(11,1,.021,[=](int j){
            return a+edge*((j+jitter(.085))/11.0)+V{jitter(.004),jitter(.004)};
        });
        b.sample(4,2,.021,[=](int j){
            return (a+edge*((j+.5)/4.0))*.745;
        });
    }
    b.rim(11,2,.105,.008);
    for(int i=0;i<5;i++) b.put(corners[i*2]*1.10,3);
}
void willow(Burst& b){
    // Ascending upper half only. Neither droop nor simulated gravity baked in.
    auto arch=[&](int n,int g,double radius,double depth,double tilt){
        b.sample(n,g,.033,[=](int i){
            double t=(i+.5+jitter(.45))/n;
            double angle=-tau*(.018+.464*t);
            double z=depth*unit();
            V v=radial(angle,(radius+jitter(.029))*std::sqrt(1-z*z));
            return V{v.x,v.y*(1.-tilt)};
        });
    };
    arch(74,0,.964,.47,0);
    arch(62,1,.840,.66,.045);
    arch(43,2,.652,.84,.06);
    arch(26,3,.888,.975,.1);
}
void peony(Burst& b){
    // The outer stars fill a thick shell rather than joining a line.
    b.shell(124,0,.919,.85,.077,.085);
    b.shell(53,1,.646,.84,.064,.075);
    b.shell(35,2,.299,.99,.034,.056);
    b.shell(24,3,.810,1.0,.103,.061);
}
void saturn(Burst& b){
    // Far arc disappears behind the globe, near arc passes across its face.
    constexpr double tilt=-.54;
    auto ring=[&](int n,double r,int group){
        for(int i=0;i<n;i++){
            double a=tau*(i+jitter(.07))/n;
            V v=V{r*std::cos(a),r*.288*std::sin(a)}.turn(tilt);
            if(std::sin(a)<0 && v.squared()<.445*.445) continue;
            b.put(v,group);
        }
    };
    ring(83,.994,0);
    ring(69,.872,1);
    b.shell(72,2,.416,.97,.025,.072);
    b.shell(22,3,.273,.99,.025,.063);
}
void thousand(Burst& b){
    // Irregular constellation of separate little blooms. One palette index
    // per flower, so even the small inner petals follow the same color.
    for(int i=0;i<13;i++){
        bool outer=i<8;
        V center=outer ? radial(tau*(i+.12+jitter(.065))/8,.785+jitter(.025))
                       : radial(tau*(i-8+.38+jitter(.06))/5,.37+jitter(.026));
        int group=outer?i%4:(i+1)%4;
        double radius=(outer?.151:.133)+jitter(.019);
        double phase=unit()*tau;
        int petals=outer?13:11;
        for(int j=0;j<petals;j++)
            b.put(center+radial(phase+tau*(j+jitter(.08))/petals,radius*(1+jitter(.082))),group);
        for(int j=0;j<5;j++)
            b.put(center+radial(phase+tau*(j+.5)/5,radius*.48),group);
        b.put(center,group);
    }
    b.rim(9,2,.076,.009);
    b.put({0,0},2);
}
} // namespace

int main(int argc,char** argv){
    if(argc!=2){
        std::cerr<<"Usage: fireworks_bake.exe output.gd\n";
        return 2;
    }
    try{
        std::array<Burst,6> all;
        chrysanthemum(all[0]);star(all[1]);willow(all[2]);
        peony(all[3]);saturn(all[4]);thousand(all[5]);
        const char* names[]={"Chrysanthemum","Star","Willow","Peony","Saturn","Thousand"};
        std::size_t seq=0;
        for(auto& b:all){
            if(b.stars.size()<150 || b.stars.size()>300) throw std::runtime_error("particle budget");
            // Prime permutation keeps all seeds distinct even after float conversion.
            for(auto& s:b.stars) s.seed=((++seq*1237)%2039+.5)/2039.;
        }
        std::ofstream out;
        out.exceptions(std::ios::badbit|std::ios::failbit);
        out.open(argv[1],std::ios::binary);
        out<<"# Generated by fireworks_bake.cpp. XY projected radius, Z group, W seed.\n"
              "extends RefCounted\n\nconst PATTERNS = [\n"<<std::fixed<<std::setprecision(7);
        for(std::size_t i=0;i<all.size();i++){
            std::cout<<names[i]<<" "<<all[i].stars.size()<<"\n";
            out<<"\t[ # "<<i<<" "<<names[i]<<"\n";
            for(const auto& s:all[i].stars)
                out<<"\t\tVector4("<<s.point.x<<", "<<s.point.y<<", "<<s.group<<", "<<s.seed<<"),\n";
            out<<"\t],\n";
        }
        out<<"]\n";
        out.close();
    }catch(const std::exception& e){
        std::cerr<<e.what()<<"\n";
        return 1;
    }
}
