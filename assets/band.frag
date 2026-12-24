#include "scene_inputs.glsl"
layout(std140) uniform BandInfo {
  vec4 colour;
  vec4 params;
  vec4 style;
  vec4 suns[32];
} band;
void main(){
  vec2 xy = v_texture_coords*2.0-1.0;
  float r = length(xy);
  float t = (r-band.params.x)/(1.0-band.params.x);
  float edge = max(fwidth(t), .000001);
  float a;
  // Evaluate derivatives before discarding fragments outside the annulus.
  float spoke = 0.0;
  if (band.style.x > 0.0) {
    float angle = atan(xy.y,xy.x)*5.093;
    spoke = abs(fract(angle+.5)-.5)/max(fwidth(angle),.000001);
  }
  if (t<0.0 || t>1.0) discard;
  if (band.style.x > 0.0) {
    a = mix(.47,.05,smoothstep(.0,band.style.x,spoke));
  } else {
    a = .66 + .06*smoothstep(0.0,.12,t) - .08*smoothstep(.12,.64,t)
      - .13*smoothstep(.64,.69,t) + .03*smoothstep(.69,.83,t) - .08*smoothstep(.83,1.0,t);
  }
  vec3 colour = band.colour.rgb;
  for(int i=0;i<32;++i){
    if(float(i)>=band.params.y) break;
    float along = min(0.0,dot(xy,band.suns[i].xy));
    if(r*r-along*along < band.params.z) colour -= band.colour.rgb*band.params.w;
  }
  // Only the fill and spokes live here. Both rims use the orbit stroke.
  a *= smoothstep(0.0,edge,min(t,1.0-t));
  frag_color = vec4(colour,1.0)*(a*band.colour.a);
}
