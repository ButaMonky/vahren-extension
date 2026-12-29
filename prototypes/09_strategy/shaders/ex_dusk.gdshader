// 夕方だけ戦場を読み、石畳の明部を金色、暗部を菫色へ。街灯はこの後で合成。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture,filter_nearest,repeat_disable;
uniform sampler2D clouds : filter_linear,repeat_enable;
uniform vec3 state;
void fragment(){
 vec3 base=textureLod(scene,SCREEN_UV,0.).rgb;
 vec3 shade=base*vec3(.77,.65,.88)+vec3(.071,.032,.106);
 float l=dot(base,vec3(.26,.65,.09));
 vec2 sun=UV+vec2(.14,.04);
 float beam=sun.y/(sun.x+.12);
 float drift=state.x*.009;
 float n=texture(clouds,vec2(beam*.30+drift,.4)).r;
 float fan=smoothstep(.30,.74,n)*(1.-smoothstep(.3,1.65,length(sun)));
 float light=clamp(1.03-.37*UV.x-.44*UV.y+.29*fan,0.,1.);
 float warmth=smoothstep(.19,.81,l+.22*light-.11);
 vec3 honey=base*vec3(1.17,.87,.58)+vec3(.095,.025,.018);
 vec3 sunset=mix(shade,honey,warmth*(.59+.41*light));
 sunset+=vec3(.145,.063,.022)*fan*(.38+.62*l)*(1.-.8*state.y);
 COLOR=vec4(sunset,state.z);
}
