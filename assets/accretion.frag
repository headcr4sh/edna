#include "scene_inputs.glsl"
#include "accretion.glsl"

layout(std140) uniform DiscInfo {
  vec4 orientation;
  vec4 sizeAndTint;
} disc;

void main() {
  vec2 p = (v_texture_coords - .5) * disc.sizeAndTint.x;
  vec4 light = accretion(p, disc.orientation.x, disc.orientation.y,
                         disc.orientation.z, disc.orientation.w, disc.sizeAndTint.y,
                         disc.sizeAndTint.w);
  light.rgb = mix(vec3(.020,.035,.051)*light.a, light.rgb, disc.sizeAndTint.z);
  frag_color = light;
}
