#version 320 es
#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform sampler2D map;
out vec4 frag_color;
float luma(vec4 c){return dot(c.rgb,vec3(.299,.587,.114))+.25*c.a;}
void main(){
  vec2 uv=FlutterFragCoord().xy/size;
  vec2 dx=vec2(1./size.x,0.),dy=vec2(0.,1./size.y);
  vec4 c=texture(map,uv);
  float l=luma(texture(map,uv-dx)),r=luma(texture(map,uv+dx));
  float t=luma(texture(map,uv-dy)),b=luma(texture(map,uv+dy));
  float lo=min(min(l,r),min(t,b)),hi=max(max(l,r),max(t,b));
  frag_color=c;
  if(hi-lo>=max(.04,.12*hi)){
    vec2 dir=vec2(t-b,r-l);
    dir=clamp(dir/(min(abs(dir.x),abs(dir.y))+.04),-4.,4.)/size;
    vec4 a=.5*(texture(map,uv-dir/6.)+texture(map,uv+dir/6.));
    vec4 wide=.5*a+.25*(texture(map,uv-dir*.5)+texture(map,uv+dir*.5));
    float y=luma(wide);
    frag_color=(y<lo||y>hi)?a:wide;
  }
}
