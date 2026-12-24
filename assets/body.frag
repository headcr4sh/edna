#version 320 es
#include <flutter/runtime_effect.glsl>

uniform vec2 center;
uniform float radius;
uniform float seed;
uniform float surface;
uniform vec3 base;
uniform float angle;
uniform float diagram;
uniform float ice;
uniform float latitude;
uniform float longitude;
uniform float perspectiveRatio;
out vec4 frag_color;

// Interpolated lattice noise. Work in body coordinates so the pattern stays
// attached to the disc as the player pans, zooms and switches views.
float hash(vec3 p) {
  vec3 q = fract(p * vec3(.1031, .1030, .0973));
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}
float sliceNoise(vec3 i, vec2 f) {
  return mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),
             mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y);
}
float noise(vec3 p) {
  vec3 i = floor(p);
  vec3 f = fract(p);
  f = f*f*(3.0-2.0*f);
  return mix(sliceNoise(i,f.xy),sliceNoise(i+vec3(0,0,1),f.xy),f.z);
}
float clouds(vec3 p) {
  return .52*noise(p)+.27*noise(p*2.13)+.14*noise(p*4.32)+.07*noise(p*9.1);
}

void main() {
  vec2 xy = (FlutterFragCoord().xy-center)/radius;
  float z = sqrt(max(0.0,1.0-dot(xy,xy)));
  // Intersect the viewing ray with the sphere. At close range the visible
  // cap ends before the equator. Rotate into the body's fixed 3D frame.
  float k = perspectiveRatio;
  vec3 normal = vec3(xy * sqrt(1.0-k*k),z+k)/(1.0+k*z);
  vec2 axis = vec2(cos(angle),sin(angle));
  float x = dot(normal.xy,axis);
  float up = dot(normal.xy,vec2(axis.y,-axis.x));
  float y = up*cos(latitude) + normal.z*sin(latitude);
  float depth = normal.z*cos(latitude) - up*sin(latitude);
  float c = cos(longitude), s = sin(longitude);
  vec3 uv = vec3(c*x+s*depth, y, c*depth-s*x);
  vec3 offset = vec3(seed, seed*.63, seed*.31);
  vec3 p = uv + offset;
  float limb = pow(1.0-z, 3.0);
  vec3 color = base;

  // Surface indices correspond to SurfaceKind in body_surface.dart.
  if (surface < 0.5) {
    float hot = clouds(p*4.0);
    float cells = noise(p*75.0 + 3.0*hot);
    float grain = noise(p*235.0);
    float flare = smoothstep(.49,.78, hot + .22*(cells-.5)+.28*(grain-.5));
    color *= .79+.33*hot+.12*cells+.09*(grain-.5);
    float activeStar = smoothstep(.18,.48,base.g);
    color += flare*mix(vec3(.12,.03,.06),vec3(.31,.28,.37),activeStar);
    color += .54*activeStar*smoothstep(.72,.93,grain+.25*(cells-.5)) + .13*limb;
  } else if (surface < 1.5) {
    color *= 1.0-.09*limb;
  } else if (surface < 2.5) {
    float wind = clouds(uv*vec3(7,21,7)+offset);
    float belt = y + .043*(wind-.5);
    float bands = clouds(vec3(uv.x*.7, belt*12.0, uv.z*.7)+offset);
    float streak = noise(vec3(uv.x*5.0,belt*88.0,uv.z*5.0)+offset);
    color *= .60+.64*bands+.18*streak;
    color += vec3(.26,.26,.24)*smoothstep(.59,.83,bands+.24*(wind-.5));
  } else if (surface < 4.5) {
    float land = clouds(p*6.0);
    if (surface < 3.5) {
      color = mix(color, vec3(.44,.40,.25),smoothstep(.57,.62,land));
    }
    float frost = smoothstep(.98-ice,1.07-ice,abs(y)+.18*(land-.5));
    float cloud = smoothstep(.52,.78,clouds(p*9.0 + land)+.09*(noise(p*85.0)-.5));
    color = mix(color,vec3(.87,.91,.91),max(.76*frost,.88*cloud));
  } else if (surface > 9.5) {
    // Broad, diffuse cloud layers obscure terrain at high pressure.
    float haze = clouds(uv*vec3(4,9,4)+offset);
    color *= .89+.22*haze;
    color += .075*smoothstep(.55,.79,haze+.18*noise(p*24.0));
  } else if (surface > 7.5) {
    // Broken frost reveals darker material along irregular margins.
    float terrain = clouds(p*4.0);
    float grain = clouds(p*29.0);
    float crust = terrain+.52*(grain-.5)+.12*(noise(p*97.0)-.5);
    float exposure = fract(seed*3.0);
    if (surface < 8.5) {
      float edge = .09+.38*exposure*exposure*exposure;
      color = mix(vec3(.55,.49,.45),color,smoothstep(edge-.07,edge+.07,crust));
    } else {
      float edge = .51+.26*exposure;
      color = mix(color,vec3(.92,.91,.89),smoothstep(edge-.05,edge+.05,crust));
    }
    color *= .79+.16*terrain+.26*grain;
  } else {
    float rock = clouds(p*5.0);
    float grain = clouds(p*37.0);
    color *= .58+.58*rock+.26*grain;
    if (surface < 5.5) {
      // Scattered impact basins, with a bright lip on one side.
      vec3 cell = p*7.0;
      float h = hash(floor(cell));
      vec3 delta = fract(cell)-.5+.42*(vec3(hash(floor(cell)-3.4),hash(floor(cell)+7.1),hash(floor(cell)+1.8))-.5);
      float rim = length(delta)/(.018+.21*h*h);
      color *= 1.0-.095*(1.0-smoothstep(.72,1.0,rim))
             +.16*smoothstep(.65,.95,rim)*(1.0-smoothstep(1.0,1.25,rim))*sign(delta.x);
    } else if (surface < 6.5) {
      float vapor = clouds(uv*vec3(9,17,9)+offset+rock);
      color = mix(color,vec3(.92,.90,.86),.70*smoothstep(.56,.78,vapor+.33*(grain-.5)));
    } else {
      color += vec3(.88,.18,.015)*smoothstep(.68,.82,grain+.46*(rock-.5));
    }
  }
  // Keep the diagram concentric with the atmosphere. Directional lighting
  // is applied separately by the Orrery.
  color *= 1.0 - diagram * .16 * (1.0-z);
  frag_color = vec4(clamp(color,0.0,1.0),1.0);
}
