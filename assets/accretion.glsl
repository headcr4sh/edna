// Apparent distances in projected black-hole radii. The scans give us a
// radius and a pole, but no gas distribution. This is an illustrative lens,
// with an analytic inverse for each image of the disc instead of ray marching.
float gasHash(vec2 p) {
  vec3 v = fract(p.xyx * vec3(.1031,.1030,.0973));
  v += dot(v, v.yzx + 33.33);
  return fract((v.x + v.y) * v.z);
}

float gasNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f*f*(3.0-2.0*f);
  return mix(mix(gasHash(i),gasHash(i+vec2(1,0)),f.x),
             mix(gasHash(i+vec2(0,1)),gasHash(i+vec2(1,1)),f.x),f.y);
}

// A circulating pattern in the plane of the disc. Use whole turns per
// animation cycle and circular coordinates to avoid a temporal or polar seam.
float streams(float r, vec2 orbit, float phase, float key, float aa) {
  if (aa >= .09) return 1.;
  float drift = phase * 3.0 + key + 3.5*r + .42*sin(phase*2.+3.*r);
  vec2 wave = vec2(cos(drift),sin(drift));
  float arc = dot(orbit,wave);
  float shear = dot(orbit,vec2(wave.y,-wave.x));
  float f = r + .018*arc + .014*gasNoise(vec2(arc*6.,r*12.+key));
  float broad = gasNoise(vec2(f*11.+key, shear*3.2));
  float fine = gasNoise(vec2(f*40., arc*8.+key));
  float dust = gasNoise(vec2(f*98.+key,shear*18.));
  return 1.0 + .84*(broad-.5)*(1.-smoothstep(.016,.09,aa))
         + .75*(fine-.5)*(1.-smoothstep(.004,.027,aa))
         + .62*(dust-.5)*(1.-smoothstep(.001,.012,aa));
}

float gasBand(float r, vec2 orbit, float phase, float key, float aa) {
  if (r < 1.18 || r > 3.35) return 0.;
  float inner = smoothstep(1.23,1.48,r);
  float outer = 1.-smoothstep(1.56,3.35,r);
  float gas = streams(r,orbit,phase,key,aa);
  return inner * outer * exp(-.95*(r-1.52)) * gas*gas;
}

// Follow the two images continuously as the observer crosses the
// equator. The image on the underside contracts toward the photon ring.
float discImage(float b, float farSide, float slope, float underside,
                vec2 orbit, float phase, float key, float aa) {
  float compression = 1.+3.8*underside;
  float impact = 1.+(b-1.)*compression;
  // A larger deflection on the far side bends the disc into an arch.
  // Solve impact² = a*r² + c*r for the original emission radius.
  float c = .28*(1.+farSide)*(1.+farSide);
  float a = slope*(1.-smoothstep(0.,.18,underside));
  float r = 2.*impact*impact / max(.001,c+sqrt(c*c+4.*a*impact*impact));
  return gasBand(r,orbit,phase,key,aa*compression) / compression;
}

// p points right and down. Roll and latitude are the same apparent
// equator used by the globe renderer, including during the camera flight.
vec4 accretion(vec2 p, float roll, float lat, float phase, float key, float px, float azimuth) {
  float b = length(p);
  if (b > 3.6) return vec4(0.);
  float aa = min(.24,1./max(1.,px));
  vec3 black = vec3(.003,.005,.012);
  if (b < 1.-aa) return vec4(black,1.);
  vec2 axis = vec2(cos(roll),sin(roll));
  vec2 u = vec2(dot(p,axis),dot(p,vec2(axis.y,-axis.x)))/max(.001,b);
  float h = sin(lat);
  float tilt = cos(lat);
  float y = u.y*tilt;
  float thick = .038 + .38*aa;
  float inv = inversesqrt(h*h+y*y+thick*thick);
  float farSide = y * inv;
  float slope = (h*h+thick*thick)*inv*inv;
  vec2 orbit = vec2(u.x*sqrt(h*h+thick*thick),u.y)*inv;
  // The projected pole can rotate by half a turn as the camera passes
  // overhead. Anchor the gas to the equatorial basis in both hemispheres.
  float cs = cos(azimuth), sn = sin(azimuth);
  mat2 basis = mat2(cs,sn,-sn,cs);
  float boost = 1.-.56*u.x*tilt;
  float footprint = aa*(1.+.51*inv);
  float emission = discImage(b,farSide,slope,max(0.,-h)*inv,basis*orbit,phase,key,footprint)
                 + discImage(b,-farSide,slope,max(0.,h)*inv,basis*vec2(orbit.x,-orbit.y),phase,key,footprint);
  float d = abs(b-1.04);
  float ring = exp(-d/max(.012,aa*.55)) + .35*exp(-d*13.);
  float glow = .13*exp(-d*3.) + .22*exp(-abs(p.y*axis.x-p.x*axis.y)*3.*tilt - abs(b-1.8)*1.6);
  float light = boost*(1.16*emission + glow + 1.65*ring);
  vec3 rgb = 1.-exp(-light*vec3(2.24,.82,.315));
  rgb += vec3(.08,.21,.4)*smoothstep(1.1,3.4,light);
  float falloff = 1.-smoothstep(2.75,3.6,b);
  vec4 gas = vec4(min(vec3(1.),rgb),min(1.,light*2.6))*falloff;
  return mix(vec4(black,1.),gas,smoothstep(1.-aa*.5,1.+aa*.5,b));
}
