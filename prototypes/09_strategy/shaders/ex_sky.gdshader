// 光源は投影影の反対側。霧の濃度は地表深度から復元した標高で減衰する。
shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/battle_surface_depth.gdshaderinc"
uniform sampler2D clouds:filter_linear,repeat_enable;
uniform sampler2D surface:filter_nearest;
uniform sampler2D visibility_map:filter_linear,repeat_disable;
uniform vec4 sight;
uniform vec2 origin;
uniform vec4 metric;
uniform vec4 params;
uniform float breeze;
uniform float coverage;
uniform bool sunny = false;
uniform vec4 reduced_area;
varying vec2 world;
void vertex(){world=reduced_area.z>0.?reduced_area.xy+UV*reduced_area.zw:(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;}
void fragment(){
 float t=params.x;
 float kind=params.y;
 float weather=params.z;
 float hour=params.w;
 bool night=hour>2.5;
 bool dusk=hour>1.5 && !night;
 bool morning=hour>0.5 && hour<1.5;
 vec2 p=UV;
 float edge=dot(p-.5,p-.5);
 float falloff=clamp(1.-p.x*.63-p.y*.74,0.,1.);
 float sun=sunny && kind==0. ? 1.-smoothstep(.0,.85,coverage) : 0.;
 vec3 col=vec3(1.,.87,.57);
 float a=0.;
 if(night){
  col=vec3(.036,.064,.18);
  a=.055+.22*smoothstep(.08,.52,edge);
 }else{
  float light=0.;
  // 太陽は画面の左上の外。投影影と同じ方向へ射す光と、地面に沿って動く薄い雲を分ける。
  float prism=0.;
  if(sun>0.){
   vec2 ray=(p+vec2(.034,.055))*vec2(1.77778,1.);
   vec2 axis=normalize(vec2(.49,.28));
   float along=dot(ray,axis);
   float side=dot(ray,vec2(-axis.y,axis.x));
   float angle=side/max(.04,along);
   float r2=dot(ray,ray);
   float aperture=texture(clouds,vec2(angle*.31+t*.003,.39+.004*t)).r;
   float grain=texture(clouds,vec2(angle*1.3-t*.001,.58+.003*t)).r;
   float shafts=smoothstep(.32,.76,aperture*.69+grain*.31);
   float halo=1./(1.+11.*r2);
   float fan=exp2(-4.*angle*angle-2.9*along);
   float silk=exp2(-155.*pow(abs(angle-.045+.025*sin(.13*t)),2.));
   float shade=texture(clouds,world*vec2(.00067,.0012)-t*vec2(.008,.002)).r;
   float open_sky=smoothstep(.18,.84,shade);
   light=(halo*(.83+.22*shafts)+fan*(.1+.93*shafts+.22*silk)+.085*open_sky)*sun;
   // 虹色の縁は弱く、雲間を光が通る時だけ浮かぶ。
   float glint=.5+.5*sin(.43*t+.5*sin(t*.19));
   float ring=length(ray-axis*.43);
   prism=glint*(.039*exp2(-2200.*abs(ring-.068)*abs(ring-.068))
       +.027*exp2(-360.*dot(ray-axis*.69,ray-axis*.69)));
  }
  if(dusk){
   col=mix(vec3(.21,.13,.33),vec3(1.,.70,.35),smoothstep(.0,.5,falloff));
   a=.045+min(.46,light*.36)+.042*falloff;
  }else{
   col=morning?vec3(1.,.85,.61):vec3(1.,.935,.68);
   a=min(.32,light*(morning?.23:.195));
   col=mix(col,vec3(.53,.9,1.),prism/max(.0001,a+prism));
   a+=prism*(1.-a);
  }
 }
 if(morning){
  float breath=texture(clouds,world*vec2(.0006,.003)-vec2(.007*t,0.)).r;
  float mist=(.035+.14*breath)*(1.-smoothstep(.1,.92,p.y));
  vec3 dawn=mix(vec3(.53,.78,.91),vec3(1.,.78,.63),falloff);
  col=mix(col,dawn,mist/max(.001,a+mist));
  a+=mist*(1.-a);
 }
 int id=int(kind);
 bool foggy=id==4 || id==5 || id==17 || id==18 || id==23 || id==24 || id==28;
 float diag=0.;
 if((foggy || id==1 || id==2 || id==3 || (id>=7 && id<=16)) && weather>0.){
  vec2 uv=world*vec2(.00045,.00095);
  float n=texture(clouds,uv-vec2(.009*t,0.)).r;
  vec3 air=night?vec3(.34,.45,.65):(dusk?vec3(.9,.67,.56):vec3(.68,.77,.86));
  float veil=(.05+.15*n)*weather;
  if(foggy){
   ivec2 ij=ivec2(floor(world-origin));
   vec4 z=texelFetch(surface,clamp(ij,ivec2(0),textureSize(surface,0)-ivec2(1)),0);
   diag=unpack_battle_depth(z.rg,z.b)-metric.x;
   float alt=diag*metric.y-(world.y-metric.z);
   float valley=1.-smoothstep(0.,78.,alt-metric.w);
   float curl=texture(clouds,uv*2.25+vec2(-.013,.003)*t).r;
   float wisp=texture(clouds,uv*vec2(1.7,4.6)+vec2(.084*curl-.021*t,n*.12)).r;
   float bank=smoothstep(.32,.68,n*.46+curl*.33+wisp*.21);
   float haze=1.-smoothstep(.05,.9,p.y);
   float glow=falloff*(.33+.67*bank);
   if(dusk)air=mix(vec3(.52,.46,.68),vec3(1.,.81,.62),clamp(glow*1.2+.13,0.,1.));
   else if(!night)air=mix(vec3(.55,.69,.81),vec3(.95,.98,1.),bank*.57+glow*.37);
   if(sight.y>.5)air=mix(vec3(.31,.025,.115),vec3(1.,.33,.37),bank*.62+.31*glow)*(night?.68:1.);
   veil=(.055+.094*haze+(.06+.45*bank)*valley)*weather*step(.5,z.b);
   if(id==18)air=mix(vec3(.57,.77,.89),vec3(1.,.88,.68),glow+.17);
   if(id==23)air=mix(vec3(.13,.29,.17),vec3(.84,.93,.22),.13+bank*.69);
   if(id==24)air=mix(vec3(.11,.045,.22),vec3(.65,.24,.84),.15+bank*.68);
   if(id==17)veil+=.13*weather*step(.5,z.b);
   veil=min(.91,veil);
  }else if(id==7 || id==8){
   air=mix(vec3(.18,.24,.38),vec3(.56,.67,.79),n);
   veil=(.08+smoothstep(.2,.72,n)*.29)*weather*(id==7?.42:1.);
  }else if(id==3 || id>=13){
   air=mix(air,vec3(.94,.97,1.),.69);
   veil*=id==13?.6:(id==14?1.79:1.13);
   if(id==15){
    float blown=texture(clouds,world*vec2(.00068,.005)-vec2(sign(breeze)*.23*t,.01*t)).r;
    veil=weather*(.18+.46*blown);
   }
   if(id==16)air*=vec3(.67,.74,.84);
  }else{
   air=mix(air,vec3(.092,.15,.29),coverage*.86);
   veil*=id==9?.55:(id==1?1.16:(id==10?1.85:2.66));
   if(id==12){
    // 遠雷の光が雲の中を広がる。明滅を短い間隔で繰り返さない。
    float f=mod(t,8.6);
    float flash=(1.-smoothstep(.0,.53,abs(f-3.1)))*weather;
    air=mix(air,vec3(.87,.91,1.),flash);
    veil+=flash*.21*(.6+falloff);
    if(flash>.001 && p.y<.38){
     float source=.23+.51*fract(sin(floor(t/8.6)+1.)*473.19);
     float zig=texture(clouds,vec2(p.y*2.7,source)).r-.5;
     float dx=p.x-source+.21*p.y+.092*zig;
     float fork=dx-.49*(p.y-.13);
     float bolt=exp2(-245.*abs(dx))+.52*exp2(-320.*abs(fork))*smoothstep(.13,.18,p.y);
     float spark=bolt*flash*(1.-smoothstep(.15,.38,p.y));
     air=mix(air,vec3(.91,.96,1.),spark);
     veil=min(.94,veil+spark*.56);
    }
   }
  }
  col=mix(col,air,veil/max(.001,a+veil));
  a+=veil*(1.-a);
 }else if(id==6 || (id>=19 && id<=22)){
  float dir=breeze<0.?-1.:1.;
  float n=texture(clouds,world*vec2(.00056,.003)-vec2(dir*.074*t,0.)).r;
  float band=texture(clouds,world*vec2(.00048,.006)-vec2(dir*.18*t,.02*t)).r;
  float veil=.055*weather*smoothstep(.52,.85,n);
  vec3 air=vec3(.94,.9,.73);
  if(id==19)veil=weather*(.04+.19*smoothstep(.39,.78,band));
  if(id==20){
   air=mix(vec3(.46,.22,.09),vec3(1.,.8,.44),band);
   veil=weather*(.28+.27*n+.19*band);
  }
  if(id==21){air=mix(vec3(.13,.12,.18),vec3(.58,.52,.5),n);veil=weather*(.18+.3*n);}
  if(id==22){air=vec3(.91,.24,.048);veil=weather*(.025+.27*n*p.y*p.y);}
  col=mix(col,air,veil/max(.001,a+veil));
  a+=veil*(1.-a);
 }else if(id>=25 && id<=27){
  // オーロラの帯とひだは両軸とも画面基準。地上の光柱と魔力は戦場座標。
  vec2 q=id==27 ? p*vec2(1.6,1.3)+vec2(.28,.43) : world*vec2(.0011,.0014);
  float x=q.x+.08*q.y;
  float ripple=texture(clouds,vec2(x*.54-.017*t,.01*t)).r;
  float fine=texture(clouds,vec2(x*4.8+.016*t,q.y*.033)).r;
  vec3 air=vec3(.26,.56,.92);
  float veil=.13*ripple;
  if(id==26){
   float bx=(x+.14*q.y)*2.65;
   float key=floor(bx);
   float seed=fract(sin(key*17.25+2.)*2345.6);
   float b=fract(bx)-(.19+.62*seed);
   float beam=exp2(-abs(b)*(15.+18.*seed))+.27*exp2(-abs(b)*9.);
   float end=.76+.21*sin(key*23.);
   beam*=smoothstep(0.,.12,min(fract(bx),1.-fract(bx)));
   veil=beam*(.38+.52*fine)*(.73+.27*sin(t*1.1+key*5.))*(1.-smoothstep(end-.32,end,p.y));
   air=mix(vec3(1.,.71,.3),vec3(1.,1.,.85),beam);
  }
  if(id==27){
   float base=.26+.105*sin(x*5.+.43*t)+.28*(ripple-.5)+.032*sin(x*13.-.74*t);
   float y=base-p.y;
   float fold=smoothstep(-.04,.04,y)*exp2(-5.2*max(y,0.));
   float fringe=exp2(-42.*abs(y));
   float second=exp2(-20.*abs(y-.21-.084*sin(8.*x+t*.52)));
   float pleat=texture(clouds,vec2(x*9.+.21*ripple+.038*t,.06*q.y)).r;
   veil=.055+(.44*fold+.31*fringe+.26*second)*(.18+fine*.6+pleat*.68);
   air=mix(vec3(.12,.98,.74),vec3(.54,.29,.99),smoothstep(.02,.22,y));
   air=mix(vec3(.035,.07,.29),air,smoothstep(.07,.28,veil));
  }
  veil=clamp(veil*weather,0.,.83);
  col=mix(col,air,veil/max(.001,a+veil));
  a+=veil*(1.-a);
 }
 if(sight.x>.15){
  if(!foggy || weather<=0.){
  ivec2 at=ivec2(floor(world-origin));
  vec4 s=texelFetch(surface,clamp(at,ivec2(0),textureSize(surface,0)-ivec2(1)),0);
  diag=unpack_battle_depth(s.rg,s.b)-metric.x;
  }
  float side=(world.x-sight.z)/sight.w;
  vec2 cell=.5*vec2(diag+side,diag-side);
  float vis=texture(visibility_map,cell/vec2(textureSize(visibility_map,0))).r;
  float fog=texture(clouds,world*vec2(.00069,.002)-vec2(.008*t,.0)).r;
  float cover=(1.-smoothstep(.035,.99,vis))*smoothstep(.15,.91,sight.x);
  vec3 far_air=mix(vec3(.32,.43,.54),vec3(.76,.83,.89),fog);
  if(sight.y>.5)far_air=mix(vec3(.19,.018,.07),vec3(.72,.095,.17),fog);
  if(id==23)far_air=mix(vec3(.12,.21,.08),vec3(.65,.79,.17),fog);
  if(id==24)far_air=mix(vec3(.086,.03,.14),vec3(.43,.13,.55),fog);
  if(night)far_air=mix(vec3(.009,.014,.045),far_air*.19,clamp(weather,0.,1.));
  float opacity=cover*(night?.997:.985);
  float total=opacity+a*(1.-opacity);
  col=(col*a*(1.-opacity)+far_air*opacity)/max(.00001,total);
  a=total;
 }
 COLOR=vec4(col,a);
}
