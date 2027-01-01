// The two sides of the same translucent cone share the same rotating
// field. Work in turns around the pole, without a longitude seam.
float jetHash(vec2 p) {
  vec3 v = fract(p.xyx * vec3(.1031,.1030,.0973));
  v += dot(v,v.yzx + 33.33);
  return fract((v.x+v.y)*v.z);
}
float jetNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f*f*(3.-2.*f);
  return mix(mix(jetHash(i),jetHash(i+vec2(1,0)),f.x),
             mix(jetHash(i+vec2(0,1)),jetHash(i+vec2(1,1)),f.x),f.y);
}

// White dwarfs show a slow, outward wind. The filaments follow the
// pole without winding around it. Integer harmonics join at the loop.
vec4 dwarfWind(float t, vec2 radial, vec4 motion, float widthPx) {
  float phase = motion.x;
  float key = motion.z;
  float detail = smoothstep(2.,16.,widthPx);
  float x = radial.x;
  float wave = 27.*t - 4.*phase + key;
  float drift = .055*sin(13.*t - 2.*phase + key);
  float filament = jetNoise(vec2(8.*(x+drift), 3.*t + .3*sin(wave)) + key);
  float wisps = jetNoise(vec2(19.*(x+drift), 5.*t + .38*cos(wave)) + key);
  float front = .5 + .5*sin(wave + filament*4. + x*3.);
  float edge = sin(wave*2. + 2.8*wisps + key);
  float veil = .39 + .68*filament + .32*front + detail*(.53*(wisps-.5) + .09*edge);
  float crossSection = exp(-2.2*x*x) * (1.-smoothstep(.58,1.,abs(x)));
  float tail = 1.-smoothstep(.32,1.,t);
  float density = veil*crossSection*tail;
  vec3 ice = mix(vec3(.68,1.42,2.1),vec3(.09,.49,1.1),smoothstep(.23,.82,t));
  vec3 light = 1.-exp(-ice*density);
  return vec4(light,light.b)*motion.w;
}

// motion = angular phase, activity, stable seed and opacity.
// radial = position on the circular cross section, seen from the camera.
vec4 jetLight(float t, vec2 radial, vec4 motion, float widthPx, float dwarf) {
  if (dwarf > .5) return dwarfWind(t,radial,motion,widthPx);
  float spin = motion.y;
  float detail = smoothstep(2.,16.,widthPx);
  float flow = motion.x - t*(3.3+24.*spin) + motion.z;
  float ripple = sin(t*39.+motion.z)*.18;
  float a = flow + ripple + .48*sin(t*16.+motion.z);
  vec2 axis = vec2(cos(a),sin(a));
  float x = dot(radial,axis);
  float y = dot(radial,vec2(-axis.y,axis.x));
  float gas = jetNoise(vec2(t*9.+motion.z,y*2.7));
  float knots = jetNoise(vec2(t*25.,x*7.+motion.z));
  float bend = (gas-.5)*.49+(knots-.5)*.19;
  float stripe = radial.x-.39*axis.x-bend;
  float w = .09 + .16*(1.-detail);
  float thread = exp(-abs(stripe)/w);
  float braid = exp(-abs(radial.x+.37*axis.x+.21*axis.y+bend)/w);
  float veil = exp(-abs(radial.x-.39*axis.x)*2.1);
  float filaments = .42+.58*jetNoise(vec2(t*63.+motion.z,y*17.));
  float beam = .48*veil + (thread+.53*braid)*(.53+1.35*gas)*mix(1.,filaments,detail);
  float taper = (1.-smoothstep(.64,1.,t))*(1.-.44*t);
  float rim = 1.-smoothstep(.24,1.,abs(radial.x));
  float intensity = (beam+.09)*taper*rim*(1.13+.55*spin);
  vec3 color = vec3(.25,.22,1.14)+vec3(.26,.37,.37)*(1.-t);
  vec3 light = 1.-exp(-color*intensity);
  return vec4(light,light.b)*motion.w;
}
