#version 320 es
#include <flutter/runtime_effect.glsl>
#include "jet.glsl"

uniform vec4 motion;
uniform vec4 projection;
out vec4 frag_color;

void main() {
  vec2 p = FlutterFragCoord().xy;
  float t = p.x / projection.x;
  float x = p.y/max(t*projection.y,.001);
  if (abs(x) >= 1.) { frag_color = vec4(0.); return; }
  float z = sqrt(max(0.,1.-x*x));
  vec4 a = jetLight(t,vec2(x,z),motion,t*projection.y,projection.z);
  vec4 b = jetLight(t,vec2(x,-z),motion,t*projection.y,projection.z);
  frag_color = a+b-a*b;
}
