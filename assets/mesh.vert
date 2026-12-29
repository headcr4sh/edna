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
  vec3 local=vertex.xyz;
  vec3 dir=vec3(-vertex.z,0,vertex.x);
  // Trade ribbons use a unit interval. The unused Y column holds the
  // signed arc angle and the radial spacing between economy lanes.
  bool trade=frame.viewport.z>0.0 && vertex.y==1.0;
  if(frame.viewport.z>0.0 && vertex.y==-1.0){
    // A straight track runs along the model's X column.
    local=vec3(vertex.x,0,0);
    dir=vec3(1,0,0);
  }else if(trade){
    float t=vertex.x;
    float angle=frame.model[1].x;
    if(angle==0.0){
      local=vec3(t,0,t*t);
      dir=vec3(1,0,2.0*t);
    }else{
      float bow=frame.model[1].y;
      vec3 radial=vec3(cos(angle*t),0,sin(angle*t));
      local=radial*(1.0+bow*t*(1.0-t));
      dir=angle*vec3(-local.z,0,local.x)+radial*bow*(1.0-2.0*t);
    }
  }
  vec3 p=(frame.model*vec4(local,1.0)).xyz;
  bool ortho=frame.viewport.w>0.0;
  float w=ortho?1.0:-p.z;
  vec2 xy=p.xy*frame.lens.xy+frame.lens.zw*w;
  v_normal=vertex.xyz;
  v_viewvector=ortho?vec3(0,0,1):-p;
  v_texture_coords=vertex.xz+.5;
  if(frame.viewport.z>0.0){
    // Project the exact ellipse tangent, then expand in logical pixels.
    vec3 tangent=mat3(frame.model)*dir;
    vec2 t=tangent.xy*w+p.xy*tangent.z;
    vec2 perpendicular=vec2(-t.y,t.x)/max(length(t),1e-12);
    xy+=perpendicular*vertex.w*frame.viewport.z*w/frame.viewport.xy;
    v_texture_coords.x=.5+.5*vertex.w;
    // Cancel perspective interpolation across the screen-space ribbon.
    // The along-track parameter still interpolates in world space.
    if(trade) v_texture_coords=vec2(.5*vertex.w*w, vertex.x);
  }
  // Reversed infinite projection. Near is measured in focus distances.
  float z=ortho?.5+p.z*.25: -frame.viewport.w;
#ifdef EDNA_WEB
  z=2.0*z-w;
#endif
  gl_Position=vec4(xy,z,w);
}
