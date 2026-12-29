#include "scene_inputs.glsl"
layout(std140) uniform GlobeInfo {
  vec4 tint;
  vec4 pose;
  vec4 detail;
  vec4 plasma;
  vec4 right;
  vec4 down;
  vec4 eye;
  vec4 suns[32];
} globe;

#define base globe.tint.rgb
#define angle globe.right.w
#define latitude globe.pose.y
#define longitude globe.pose.z
#define diagram globe.pose.w
#define seed globe.detail.x
#define surface globe.detail.y
#define ice globe.detail.z
#define lavaExposure globe.detail.w
#define activityPhase globe.plasma.x
#define stellarDetail globe.plasma.y
#define lavaPass 0.0
#define bodyPixels abs(globe.eye.w)
#include "surface.glsl"

vec3 shadeGlobe(vec3 n) {
  vec3 normal = vec3(dot(n,globe.right.xyz),dot(n,globe.down.xyz),dot(n,globe.eye.xyz));
  float z = clamp(dot(n,normalize(v_viewvector)),0.0,1.0);
  float daylight = 1.0;
  for (int i=0; i<32; ++i) {
    if (float(i) >= globe.plasma.z) break;
    daylight -= globe.plasma.w * (1.0-smoothstep(-.10,.10,dot(n,globe.suns[i].xyz)));
  }
  vec3 colour = surfaceColour(normal,z,daylight);
  if (globe.down.w > 0.0) colour = airlight(colour,z,daylight,globe.down.w);
  if (globe.pose.x > 0.0 && z*z < 2.0*globe.pose.x) colour=vec3(.255,.275,.29);
  return mix(vec3(.020,.035,.051),colour,globe.tint.a);
}

void main() {
  // Positive for parallel projection, negative for perspective.
  float radiusPx = globe.eye.w;
  // Parallel projection preserves the sphere's local XY across triangles.
  // Compute fractional coverage even when hardware MSAA is unavailable.
  vec2 p = v_normal.xy * (radiusPx + 1.0);
  float distancePx = radiusPx - length(p);
  float coverage = radiusPx > 0.0 ? clamp(distancePx + .5, 0.0, 1.0) : 1.0;

  // MSAA only smooths geometry. Sample the rotating terrain on a rotated
  // grid too, converging to one sample as fine detail becomes resolvable.
  float spread = radiusPx != 0.0 ? 1.0 - smoothstep(64.0, 128.0, abs(radiusPx)) : 0.0;
  int count = spread > 0.0 ? 4 : 1;
  vec2 offsetPx = vec2(.375,.125) * spread;
  vec3 dx = dFdx(v_normal);
  vec3 dy = dFdy(v_normal);
  vec3 colour = vec3(0.0);
  for (int i=0; i<count; ++i) {
    vec3 n = v_normal;
    if (radiusPx > 0.0) {
      vec2 xy = (p + offsetPx) / radiusPx;
      n = vec3(xy,sqrt(max(0.0,1.0-dot(xy,xy))));
    } else if (spread > 0.0) {
      n += dx * offsetPx.x + dy * offsetPx.y;
    }
    offsetPx = vec2(-offsetPx.y,offsetPx.x);
    colour += shadeGlobe(normalize(n));
  }
  frag_color = vec4(colour / float(count),1.0) * coverage;
}
