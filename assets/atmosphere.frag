#version 320 es
#include <flutter/runtime_effect.glsl>

uniform vec2 center;
uniform float radius;
uniform float extent;
uniform vec3 sun;
uniform float weight;
out vec4 frag_color;

void main() {
  vec2 p = FlutterFragCoord().xy - center;
  float r = length(p);
  float h = clamp((r - radius) / extent, 0.0, 1.0);
  // A dense lower atmosphere fades into a much fainter blue haze.
  float density = (.36 * exp(-9.0*h) + .64 * (1.0 - h))
                  * (1.0 - smoothstep(.65, 1.0, h));
  float incidence = dot(p / max(r, .001), sun.xy) + sun.z;
  float light = mix(.24, 1.0, smoothstep(-.18, .18, incidence));
  vec3 colour = mix(vec3(.14,.58,1.0), vec3(.70,.90,1.0), exp(-9.0*h));
  float alpha = density * light * weight;
  frag_color = vec4(colour * alpha, alpha);
}
