#include "scene_inputs.glsl"
layout(std140) uniform TrackInfo {
  vec4 colour;
  vec4 stroke;
} track;

void main() {
  // The ribbon extends one logical pixel past each edge. Integrate the
  // stroke over the pixel footprint even on targets without multisampling.
  float across = track.stroke.z > 0.0
      ? v_texture_coords.x / v_viewvector.z
      : v_texture_coords.x - 0.5;
  float offset = across * track.stroke.y;
  float pixel = max(fwidth(offset), 0.00001);
  float distanceToEdge = abs(offset) - 0.5 * track.stroke.x;
  float coverage = 1.0 - smoothstep(-0.65 * pixel, 0.65 * pixel, distanceToEdge);
  vec3 rgb=track.colour.rgb;
  if(track.stroke.z>0.0){
    float phase=fract(v_texture_coords.y*track.stroke.z-track.stroke.w);
    float head=smoothstep(.26,.34,phase)*(1.0-smoothstep(.34,.38,phase));
    float glow=.24*exp(-abs(offset)/track.stroke.x);
    coverage=max(coverage,glow)*(.32+.68*smoothstep(0.0,.32,phase)*(1.0-smoothstep(.34,.38,phase)));
    rgb=mix(rgb,vec3(1.0),.87*head);
  }
  frag_color = vec4(rgb, 1.0) * (track.colour.a * coverage);
}
