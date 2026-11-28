uniform int overlay_flags=0;
uniform int contour_interval=6;
uniform float highest=1.;
uniform int walk_step=6;
uniform int visual_step=6;
uniform sampler2D overlay_data : filter_nearest, repeat_disable;

vec3 marked_surface(vec3 base, ivec2 c, vec2 point) {
	if (overlay_flags==0 && display_mode!=4) return base;
	ivec4 bits=ivec4(round(texelFetch(overlay_data,c,0)*255.));
	float h=height_at(c);
	if ((overlay_flags & 1)!=0) {
		float t=3.*h/max(1.,highest);
		vec3 color=t<1.?mix(vec3(0,0,1),vec3(0,1,0),t):t<2.?mix(vec3(0,1,0),vec3(1,1,0),t-1.):mix(vec3(1,1,0),vec3(1,0,0),t-2.);
		base=mix(base,color,.35);
	}
	if ((overlay_flags & 2)!=0 && (bits.r & 1)!=0) base=mix(base,vec3(1,0,0),.45);
	if ((overlay_flags & 8)!=0 && (bits.r & 2)!=0) base=mix(base,vec3(.2,.45,1.),.45);
	vec2 f=fract(point),px=max(fwidth(point),vec2(.0001));
	for(int axis=0;axis<2;axis++) {
		if(px[axis]>.45) continue;
		bool negative=f[axis]<.5;
		float distance_to_edge=min(f[axis],1.-f[axis])/px[axis];
		if(distance_to_edge>1.) continue;
		ivec2 d=axis==0?ivec2(1,0):ivec2(0,1);
		ivec2 left=c-(negative?d:ivec2(0)), right=left+d;
		if(any(lessThan(left,ivec2(0)))||any(greaterThanEqual(right,dimensions))) continue;
		ivec4 a=ivec4(round(texelFetch(overlay_data,left,0)*255.)), b=ivec4(round(texelFetch(overlay_data,right,0)*255.));
		float v=height_at(left),w=height_at(right),diff=abs(v-w);
		int edge=axis==0?a.g:a.b;
		bool steep=edge==2 || (edge==0 && diff>0. && (((a.r|b.r)&4)!=0 || diff>float(visual_step)));
		if(display_mode==4 && steep && ((a.r|b.r)&8)==0) base=vec3(.992,.506,.435);
		float step_size=float(contour_interval);
		if((overlay_flags&16)!=0 && floor(v/step_size)!=floor(w/step_size)) {
			bool major=floor(v/(step_size*5.))!=floor(w/(step_size*5.));
			if(major || distance_to_edge<=.5) base=mix(base,vec3(1),major?.8:.45);
		}
		if((overlay_flags&4)!=0 && diff>float(walk_step) && distance_to_edge<=.75) base=vec3(1,0,0);
		if((overlay_flags&32)!=0 && (edge!=0 || (steep && ((a.r|b.r)&8)==0)))
			base=edge==1?vec3(.318,.839,.671):edge==2?vec3(.867,.376,.573):vec3(.906,.675,.322);
	}
	return base;
}
