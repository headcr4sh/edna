#include "scene_inputs.glsl"
#include "jet.glsl"
layout(std140) uniform JetInfo {
  vec4 motion;
  vec4 projection;
} jet;

void main() {
  float t = abs(v_normal.z);
  vec2 radial = v_normal.xy * sign(v_normal.z) / max(t,1e-10);
  frag_color = jetLight(t,radial,jet.motion,t*jet.projection.x,jet.projection.z);
}
