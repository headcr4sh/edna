#version 320 es

#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;
uniform sampler2D u_overlay;
uniform vec2 u_curvature;

out vec4 frag_color;

void main() {
  vec2 centered = 2.0 * FlutterFragCoord().xy / u_size - 1.0;
  float radius_squared = dot(centered, centered);
  // Reverse the curvature while keeping the four viewport corners fixed.
  vec2 scale = 1.0 + u_curvature * (2.0 - radius_squared);
  vec2 uv = 0.5 + 0.5 * centered * scale;
  vec4 sample_color = texture(u_overlay, clamp(uv, 0.0, 1.0));
  vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
  frag_color = sample_color * inside.x * inside.y;
}
