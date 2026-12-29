// 軌道は開花からの相対秒で求める。星の尾も同じ軌道を時差でたどる。
shader_type canvas_item;
render_mode unshaded, blend_add;
uniform float age;
uniform float radius;
uniform float shape;
uniform vec2 drift;
uniform vec2 ascent;
uniform vec4 outer : source_color;
uniform vec4 inner : source_color;
uniform vec4 core : source_color;
varying vec4 light;
varying vec2 falloff;
varying float sprite;

vec2 path(vec2 d, float t, float willow, float seed) {
	float reach = (1.0-exp(-3.05*t))*(1.0+.04*sin(seed*27.0)*willow);
	float drop = t*t*mix(.095,.27,willow)*(1.0+seed*.24);
	return d*radius*reach+vec2(drift.x*t*t+willow*4.0*sin(t*6.+seed*90.)*t,drop*radius);
}

void vertex(){
	vec2 d=VERTEX;
	float seed=COLOR.r;
	float group=round(COLOR.g*3.);
	float mode=round(COLOR.b*3.);
	float willow=float(shape==2.);
	bool point=UV.x>1.5;
	float lag=point?0.:UV.x;
	vec2 quad=vec2(UV.x-3.,UV.y);
	float span=mix(.35,1.04,willow);
	if (shape==3.) span=.115;
	if (shape==1.||shape==4.) span=.19;
	float t=max(0.,age-lag*span-.047*seed);
	float life=mix(1.02+seed*.68,1.95+seed*.65,willow);
	vec3 tint=group<.5?outer.rgb:(group<1.5?inner.rgb:core.rgb);
	if(group>2.5)tint=mix(outer.rgb,vec3(1.,.63,.21),seed);
	float phase=smoothstep(.29,.86,t/life);
	tint=mix(tint,group<.5?inner.rgb:outer.rgb,phase*.72);
	float sparkle=sin(42.*t+seed*210.)*.5+.5;
	vec3 gold=vec3(1.,.54,.12);
	tint=mix(tint,gold,willow*(.15+.62*lag));
	float shine=1.-smoothstep(life*.46,life,t);
	shine*=mix(1.,.23+sparkle*.98,phase);
	float alpha=shine*step(.001,t)*(1.-smoothstep(.68,1.,lag));
	vec2 pos=path(d,t,willow,seed);
	sprite=point?1.:0.;
	falloff=point?quad:vec2(lag,UV.y);
	if(point){
		float r=(6.0+seed*4.1)*(.76+.34*shine);
		pos+=quad*r;
		tint=mix(tint,vec3(1.,.96,.78),.04+.13*sparkle);
	}else{
		vec2 next=path(d,t+.016,willow,seed);
		vec2 tangent=normalize(next-pos+vec2(.0001,0.));
		pos+=vec2(-tangent.y,tangent.x)*UV.y*(1.18+.49*seed)*(1.-.55*lag);
		alpha*=mix(.98,.69,willow)*(1.-lag*.8)*smoothstep(.0,.17,t);
	}
	// 升り火の尾と芯。頂点で開花中心へ合流する。
	if(mode==1.){
		float u=clamp(1.+age-lag*.59,0.,1.);
		pos=ascent*(1.-u)*(1.-u*.6)+vec2(3.*sin(u*21.)*(1.-u),0.);
		if(point){pos+=quad*10.;}else{pos.x+=UV.y*(2.-lag);}
		alpha=smoothstep(.0,.12,u)*(1.-lag)*(1.-smoothstep(-.04,.03,age));
		tint=mix(vec3(1.,.93,.65),vec3(1.,.25,.025),lag);
	}
	// 爆心の短い閃光に色の余韻を残す。
	if(mode==2.){
		pos=quad*radius*(.45+.55*smoothstep(0.,.5,age));
		tint=mix(vec3(1.,.82,.51),outer.rgb,smoothstep(0.,.23,age));
		alpha=step(0.,age)*(.85*exp(-14.*max(0.,age))+.16*(1.-smoothstep(.08,1.,age)));
		sprite=2.;
	}
	// 尾から離れて落ちる細かな金粉。
	if(mode==3.){
		float delay=.16+seed*.69;
		float dt=max(0.,age-delay);
		pos=path(d,delay,willow,seed)+vec2(sin(138.*seed)*9.+drift.x*dt,23.*dt+34.*dt*dt)*dt;
		pos+=quad*(1.7+1.55*sparkle);
		tint=mix(gold,vec3(1.,.91,.64),seed);
		alpha=step(delay,age)*(1.-smoothstep(.03,.64+willow*.74,dt))*(.18+.82*sparkle);
	}
	VERTEX=pos;
	light=vec4(tint,alpha);
}

void fragment(){
	float r=length(falloff);
	float value=1.-smoothstep(.0,1.,abs(falloff.y));
	if(sprite>.5){
		vec2 axis=abs(falloff);
		float glint=pow(max(0.,1.-min(axis.x,axis.y)*11.),2.)*max(0.,1.-r);
		value=pow(max(0.,1.-r),3.)*.69+1.60*exp(-43.*r*r)+.40*glint;
		if(sprite>1.5)value=pow(max(0.,1.-r),3.);
	}
	COLOR=vec4(light.rgb+vec3(.32,.29,.23)*smoothstep(1.3,2.6,value),light.a*value);
}
