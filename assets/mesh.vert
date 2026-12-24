layout(std140) uniform Frame {
  mat4 model;
  vec4 lens;
  vec4 viewport;
} frame;
in vec4 vertex;
out highp vec3 v_normal;
out highp vec3 v_viewvector;
out highp vec2 v_texture_coords;

void main(){
  vec3 p=(frame.model*vec4(vertex.xyz,1.0)).xyz;
  bool ortho=frame.viewport.w>0.0;
  float w=ortho?1.0:-p.z;
  vec2 xy=p.xy*frame.lens.xy+frame.lens.zw*w;
  v_normal=vertex.xyz;
  v_viewvector=ortho?vec3(0,0,1):-p;
  v_texture_coords=vertex.xz+.5;
  if(frame.viewport.z>0.0){
    // Project the exact ellipse tangent, then expand in logical pixels.
    vec3 tangent=mat3(frame.model)*vec3(-vertex.z,0,vertex.x);
    vec2 t=tangent.xy*w+p.xy*tangent.z;
    vec2 perpendicular=vec2(-t.y,t.x)/max(length(t),1e-12);
    xy+=perpendicular*vertex.w*frame.viewport.z*w/frame.viewport.xy;
    v_texture_coords.x=.5+.5*vertex.w;
  }
  // Reversed infinite projection. Near is measured in focus distances.
  float z=ortho?.5+p.z*.25: -frame.viewport.w;
#ifdef EDNA_WEB
  z=2.0*z-w;
#endif
  gl_Position=vec4(xy,z,w);
}
