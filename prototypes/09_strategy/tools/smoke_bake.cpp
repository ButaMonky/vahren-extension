// 戦闘用の煙4種を生成。16角8コマの明暗と不透明度を事前計算する。
// g++ -std=c++17 smoke_bake.cpp -o smoke_bake.exe
// smoke_bake.exe smoke_pixels.gd
#include <algorithm>
#include <cmath>
#include <fstream>
#include <string>
using namespace std;

static double sat(double x) { return clamp(x,0.,1.); }
static double blob(double x,double y,double r) { return 1.-hypot(x,y)/r; }

static string sheet(int k) {
    const char *hex="0123456789abcdef";
    string data;
    auto byte=[&](double v) {
        int a=int(round(sat(v)*255));
        data+=hex[a/16]; data+=hex[a%16];
    };
    for(int j=0;j<16;j++) for(int i=0;i<128;i++) {
        double t=(i/16)/7., x=((i%16)-7.5)/8., y=(j-7.5)/8.;
        double u=x/(.64+.36*t), v=y/(.70+.30*t);
        double a=0.,light=0.;
        if(k==0 || k==2) {
            // 木の煙は不規則な渦、油煙は密な瘤を重ねる。
            double r=k==0?.44:.55;
            double d=blob(u,v,r);
            for(int l=0;l<6;l++) {
                double angle=l*1.0472+.86*t+.24*sin(l*7.+2.*t);
                d=max(d,blob(u-.39*cos(angle),v-.37*sin(angle),.29+.08*cos(l*4.+3.*t)));
            }
            double grain=sin(14*u-4*t)*sin(16*v+2*t)+.47*cos(22*u+12*v+5*t);
            a=sat((d+.12*grain+.12)*(k==0?1.28:2.1));
            light=.67-.22*v-.15*u+.12*grain;
        } else if(k==1) {
            // 白い薄煙。二筋の流れが離れ、先端でほどける。
            for(int side:{-1,1}) {
                double dx=u-.21*sin(4*v+4*t)-side*(.13+.11*t);
                a=max(a,sat(blob(dx*2.8,v,.83)*1.6));
            }
            light=.9-.1*v;
        } else {
            // セル調。輪郭と上面の明部を段階化。
            double d=max(blob(u+.30,v-.05,.40),blob(u-.32,v+.08,.42));
            d=max(d,blob(u-.14*sin(t*5),v+.27,.53));
            d=max(d,blob(u,v-.24,.39));
            a=d>0?1.:0.;
            light=d<.13?.39:(v<-.06?.98:.69);
        }
        if(i%16==0||i%16==15||j==0||j==15) a=0.;
        byte(a>0?light:0);byte(a);
    }
    return data;
}

int main(int argc,char **argv) {
    if(argc!=2) return 1;
    ofstream f(argv[1],ios::binary);
    f<<"# smoke_bake.cpp で生成した煙4種の明暗・透明度。手編集不要。\nextends RefCounted\n\nconst DATA := [\n";
    for(int k=0;k<4;k++) f<<"\t\""<<sheet(k)<<"\",\n";
    f<<"]\n";
    f.close();
    return !f;
}
