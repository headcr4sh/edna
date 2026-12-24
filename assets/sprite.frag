#include "scene_inputs.glsl"
uniform sampler2D icon;
layout(std140) uniform SpriteInfo {
  vec4 tint;
} sprite;
void main(){
  vec2 dx=dFdx(v_texture_coords),dy=dFdy(v_texture_coords);
  vec4 sum=vec4(0.0);
  for(int x=-2;x<=2;++x)for(int y=-2;y<=2;++y)
    sum+=texture(icon,v_texture_coords+.2*(float(x)*dx+float(y)*dy));
  frag_color=sum*(sprite.tint.a/25.0);
}
