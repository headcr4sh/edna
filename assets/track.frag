#include "scene_inputs.glsl"
layout(std140) uniform TrackInfo {
  vec4 colour;
  vec4 stroke;
} track;

void main() {
  // The ribbon extends one logical pixel past each edge. Integrate the
  // stroke over the pixel footprint even on targets without multisampling.
  float offset = (v_texture_coords.x - 0.5) * track.stroke.y;
  float pixel = max(fwidth(offset), 0.00001);
  float distanceToEdge = abs(offset) - 0.5 * track.stroke.x;
  float coverage = 1.0 - smoothstep(-0.65 * pixel, 0.65 * pixel, distanceToEdge);
  frag_color = vec4(track.colour.rgb, 1.0) * (track.colour.a * coverage);
}
