#version 320 es
#include <flutter/runtime_effect.glsl>

uniform vec2 center;
uniform float radius;
uniform float perspectiveRatio;
uniform float darkness;
uniform vec3 sun;
out vec4 frag_color;

void main() {
  // Same perspective ray/sphere intersection as the surface in body.frag.
  vec2 xy = (FlutterFragCoord().xy - center) / radius;
  float z = sqrt(max(0.0, 1.0 - dot(xy, xy)));
  float k = perspectiveRatio;
  vec3 normal = vec3(xy * sqrt(1.0 - k*k), z+k) / (1.0 + k*z);
  // Keep the midpoint on the geometric horizon at every zoom level.
  float daylight = smoothstep(-0.10, 0.10, dot(normal, sun));
  frag_color = vec4(0.0, 0.0, 0.0, darkness * (1.0 - daylight));
}
