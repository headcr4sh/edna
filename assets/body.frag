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
uniform float activityPhase;
uniform float stellarDetail;
uniform float lavaExposure;
uniform float lavaPass;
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

// Broad active regions stay attached to the rotating sphere. Two currents
// distort the smaller cells locally, with the finest granules moving fastest.
vec3 photosphere(vec3 uv, vec3 offset, float limb) {
  float region = .73*noise(uv*13.0+offset)+.27*noise(uv*37.0-offset);
  vec3 small = base;
  if (stellarDetail < 1.0) {
    float flecks = noise(uv*87.0+offset);
    small *= .83+.22*region+.14*flecks;
    small += .29*smoothstep(.70,.96,flecks+.36*(region-.5));
    if (stellarDetail == 0.0) return small + .13*limb;
  }
  float t = activityPhase + seed;
  vec3 drift = vec3(cos(t),sin(t),sin(2.0*t));
  vec3 eddy = vec3(sin(5.0*t),cos(5.0*t),cos(3.0*t));
  vec3 flow;
  flow.x = noise(uv*28.0+offset+eddy);
  flow.y = noise(uv*34.0-offset-drift+eddy.yzx);
  flow.z = noise(uv*19.0+offset.yzx+drift.zxy-eddy.zxy);
  flow -= .5;
  float hot = smoothstep(.52,.92,region+.24*flow.z);
  float cells = noise(uv*87.0+offset+3.8*flow);
  float grain = noise(uv*570.0+offset+15.0*flow+.65*cells);
  grain += .42*(noise(uv*362.0-offset-11.0*flow.zxy)-.5);
  float bright = smoothstep(.18,.48,base.g);
  float activity = smoothstep(.49,.93,grain+.44*(cells-.5));
  vec3 flares = mix(vec3(.12,.03,.06),vec3(.31,.28,.37),bright);
  vec3 color = base*(.93+.14*region+.16*(cells-.5)+.08*(grain-.5));
  color += flares*hot*(.38+1.7*activity);
  color += bright*vec3(.10,.19,.32)*smoothstep(.79,1.06,grain+.33*(cells-.5));
  return mix(small,color,stellarDetail) + .13*limb;
}

// Eroded margins around broad molten regions, with cooler fragments
// floating on top. All scales rotate in the same frame as the crust.
vec3 volcanicSurface(vec3 uv, vec3 offset, float z) {
  float drift = noise(uv*3.0+offset);
  vec3 p = uv*(5.6-1.6*lavaExposure) + offset + .72*(drift-.5);
  float relief = clouds(p);
  float rubble = noise(uv*54.0-offset);
  float grit = noise(uv*143.0+offset);
  float field = relief + .085*(rubble-.5) + .055*(grit-.5);
  float edge = .745 - .175*lavaExposure;
  vec3 color = vec3(0);
  if (lavaPass < 1.5) {
    float ash = clouds(uv*6.0-offset+1.6*relief);
    vec3 crust = base*(.46+.86*ash+.18*drift+.05*(grit-.5));
    crust += base*smoothstep(.57,.84,ash)*.30;
    float rim = smoothstep(edge-.070,edge-.006,field);
    color = mix(crust,vec3(.105,.068,.078),rim*(.78+.22*lavaExposure));
    color *= 1.0-diagram*.25*(1.0-z);
  }
  // In the Orrery only the crust receives the day/night shadow.
  if (lavaPass != 1.0) {
    float melt = smoothstep(edge-.03,edge+.085,field);
    float heat = field-edge + .13*(grit-.5) + .04*(rubble-.5);
    vec3 fire = vec3(.25,.017,.008);
    fire += vec3(.56,.09,.015)*smoothstep(.0,.17,heat);
    fire += vec3(.18,.29,.042)*smoothstep(.13,.25,heat);
    fire += vec3(.08,.46,.32)*smoothstep(.18,.29,heat);
    color += melt*fire*(.51+.49*lavaExposure);
  }
  return color;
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
    color = photosphere(uv,offset,limb);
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
  } else if (surface > 11.5) {
    // Opaque vapour with diffuse swirls and small dark breaks.
    float veil = clouds(uv*4.0+offset);
    float gaps = clouds(uv*19.0-offset+veil);
    color *= .81+.34*veil+.1*gaps;
    color -= .16*smoothstep(.76,.87,gaps+.35*(veil-.5));
  } else if (surface > 10.5) {
    // Fine metallic grains with pale inclusions in cooler, solid areas.
    float ore = clouds(uv*7.0+offset);
    float flecks = noise(uv*78.0-offset);
    color *= .57+.38*ore+.46*flecks;
    color += vec3(.19,.21,.26)*smoothstep(.61,.85,ore+.16*(flecks-.5));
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
  } else if (surface > 6.5) {
    frag_color = vec4(clamp(volcanicSurface(uv,offset,z),0.0,1.0),1.0);
    return;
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
    } else {
      float vapor = clouds(uv*vec3(9,17,9)+offset+rock);
      color = mix(color,vec3(.92,.90,.86),.70*smoothstep(.56,.78,vapor+.33*(grain-.5)));
    }
  }
  // Keep the diagram concentric with the atmosphere. Directional lighting
  // is applied separately by the Orrery.
  color *= 1.0 - diagram * .16 * (1.0-z);
  frag_color = vec4(clamp(color,0.0,1.0),1.0);
}
