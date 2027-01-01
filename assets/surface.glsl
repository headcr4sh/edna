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

// SurfaceKind indices arrive as exact, uniform floats in both renderers.
const float kStar = 0.;
const float kCompact = 1.;
const float kBands = 2.;
const float kEarth = 3.;
const float kWater = 4.;
const float kAmmonia = 5.;
const float kBareAmmonia = 6.;
const float kLava = 7.;
const float kIce = 8.;
const float kRockyIce = 9.;
// 10 is the default rocky terrain in minerals().
const float kMetal = 11.;
const float kSulphur = 12.;
// 13 is the default haze in overcast().
const float kVapour = 14.;
const float kCalmWater = 15.;
const float kBrokenCloud = 16.;
const float kBandedTauri = 17.;
const float kRedTauri = 18.;
const float kGoldTauri = 19.;
const float kBlackHole = 20.;

// On cold T Tauri stars the broad belts stay in place as their edges
// churn. The blue channel stays almost constant across the disc.
vec3 tauriBelts(vec3 uv, vec3 offset, float region, vec3 flow) {
  float drift = noise(uv*vec3(3.,7.,3.)+offset);
  float lat = uv.y + .034*(drift-.5) + .012*(region-.5) + .015*flow.y;
  float front = sin(lat*(12.+6.*fract(seed))+seed);
  float streak = noise(vec3(uv.x*2.,lat*14.,uv.z*2.)-offset);
  float belt = smoothstep(.24,1.05,front+2.7*(streak-.5)+.48*flow.x);
  vec3 colour = base + vec3(.056,.102,.006)*(belt-.29);
  colour.r += .16*(drift-.5) + .043*(region-.5);
  return colour;
}

// Broad active regions stay attached to the rotating sphere. Two currents
// distort the smaller cells locally, with the finest granules moving fastest.
vec3 photosphere(vec3 uv, vec3 offset, float limb) {
  float scale = surface == kStar ? 13. : 7.;
  float region = .73*noise(uv*scale+offset)+.27*noise(uv*37.0-offset);
  vec3 small = base;
  if (surface == kStar && stellarDetail < 1.0) {
    float flecks = noise(uv*87.0+offset);
    small *= .83+.22*region+.14*flecks;
    small += .29*smoothstep(.70,.96,flecks+.36*(region-.5));
    if (stellarDetail == 0.0) return small + .13*limb;
  }
  if (surface != kStar && stellarDetail == 0.) {
    if (surface == kBandedTauri) return tauriBelts(uv,offset,region,vec3(0));
    return base + .18*(region-.5);
  }
  float t = activityPhase + seed;
  vec3 drift = vec3(cos(t),sin(t),sin(2.0*t));
  vec3 eddy = vec3(sin(5.0*t),cos(5.0*t),cos(3.0*t));
  vec3 flow;
  flow.x = noise(uv*28.0+offset+eddy);
  flow.y = noise(uv*34.0-offset-drift+eddy.yzx);
  flow.z = noise(uv*19.0+offset.yzx+drift.zxy-eddy.zxy);
  flow -= .5;
  if (surface == kBandedTauri) {
    return tauriBelts(uv,offset,region,flow*stellarDetail);
  }
  float hot = smoothstep(.52,.92,region+.24*flow.z);
  float cells = noise(uv*87.0+offset+3.8*flow);
  float grain = noise(uv*570.0+offset+15.0*flow+.65*cells);
  grain += .42*(noise(uv*362.0-offset-11.0*flow.zxy)-.5);
  float bright = smoothstep(.18,.48,base.g);
  float activity = smoothstep(.49,.93,grain+.44*(cells-.5));
  if (surface == kRedTauri || surface == kGoldTauri) {
    // The red examples vary mostly in red and blue. On the warmer stars
    // it is the yellow flecks inside active regions that stand out.
    vec3 colour;
    if (surface == kRedTauri) {
      float mottling = region + .22*(cells-.5) + .16*(grain-.5);
      float pigment = smoothstep(.30,.54,mottling) - .70;
      colour = base + vec3(.135,.008,.19)*pigment;
      colour.rb += .043*(grain-.5) + .055*hot*activity;
    } else {
      float sparks = hot*(.72+2.2*activity);
      colour = base + vec3(.10,.038,.018)*(region-.5);
      colour += vec3(.09,.35,.23)*(sparks-.13);
    }
    return mix(base+.18*(region-.5),colour,stellarDetail);
  }
  vec3 flares = mix(vec3(.12,.03,.06),vec3(.31,.28,.37),bright);
  vec3 color = base*(.93+.14*region+.16*(cells-.5)+.08*(grain-.5));
  color += flares*hot*(.38+1.7*activity);
  color += bright*vec3(.10,.19,.32)*smoothstep(.79,1.06,grain+.33*(cells-.5));
  return mix(small,color,stellarDetail) + .13*limb;
}

// Eroded margins around broad molten regions, with cooler fragments
// floating on top. All scales rotate in the same frame as the crust.
vec3 volcanicSurface(vec3 uv, vec3 offset, float z, float daylight) {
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
    color *= daylight * (1.0-diagram*.25*(1.0-z));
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

// The optical path through a thin atmosphere grows towards the limb.
// Keep the centre clear and let the existing lighting dim the night side.
vec3 airlight(vec3 colour, float z, float daylight, float opacity) {
  float edge = 1.0 - z;
  float haze = edge * edge;
  float rim = haze * haze;
  vec3 sky = mix(vec3(.19,.51,.95), vec3(.70,.90,1.0), rim);
  return mix(colour, sky * daylight, opacity * (.42 * haze + .55 * rim));
}

// Stretch the latitude field around small elliptical storm cells. Everything
// is sampled on the sphere, including across the longitude seam.
vec3 belts(vec3 uv, vec3 offset) {
  vec3 cell = uv*vec3(4.,8.,4.) + offset;
  float chance = hash(floor(cell));
  vec3 delta = fract(cell)-.5;
  float eye = length(delta);
  float spot = 1.-smoothstep(.06,.32,eye);
  float rough = fract(seed*1.79);
  float wind = clouds(uv*vec3(5.,15.,5.)+offset);
  float lat = uv.y + (.016+.125*rough*rough)*(wind-.5) - .16*spot*delta.y;
  vec3 jet = vec3(uv.x,lat*(8.+10.*fract(seed)),uv.z);
  float bands = clouds(jet+offset);
  float fines = noise(jet*vec3(6.,7.,6.)-offset);
  float zone = bands+.06*(fines-.5)+.34*rough*(wind-.5);
  float stripe = smoothstep(.40,.58,zone)-.5;
  float contrast = .46 + .90*fract(seed*.73);
  float value = .52*(bands-.5)+.15*stripe+.09*(fines-.5);
  vec3 colour = base*(1.+value*contrast);
  if (base.g < .17 && base.r > 2.*base.g) {
    // Substellar companions have alternating crimson and amber belts.
    colour = base + vec3(.085,.105,-.014)*stripe + .04*(wind-.5);
  } else {
    float rim = smoothstep(.12,.20,eye)*(1.-smoothstep(.20,.30,eye));
    float storms = smoothstep(.55,.82,chance)*(.25+.75*rough);
    colour += storms*(spot-.55*rim)*(chance>.85 ? vec3(.23,.20,.18) : -.48*base);
    colour += vec3(.11,.08,.04)*smoothstep(.68,.81,zone);
  }
  return colour;
}

// Shear broad, broken fronts along the prevailing winds. Only a few
// depressions curve the front locally. Fine cloud drifts across the curl
// so it cannot wind into concentric rings.
float weather(vec3 uv, vec3 offset) {
  float wind = noise(uv*vec3(3.,7.,3.)+offset)-.5;
  float drift = noise(uv*8.-offset)-.5;
  vec3 flow = uv + vec3(.13*wind,.12*drift,.13*drift);
  vec3 cell = flow*1.85+offset;
  vec3 d = fract(cell)-.5;
  float strength = smoothstep(.48,.93,hash(floor(cell)));
  float twist = strength*(1.-smoothstep(.0,.48,length(d)));
  float a = twist*(flow.y*1.85 < d.y ? -2.1 : 2.1);
  vec3 tangent = d - uv*dot(uv,d);
  flow += ((cos(a)-1.)*tangent + sin(a)*cross(uv,d))/1.85;
  vec3 p = flow*vec3(8.,15.,8.) + offset;
  float wisp = noise(flow*vec3(39.,85.,39.)-offset);
  float weatherFront = clouds(p + vec3(.52,-.30,.42)*(wisp-.5));
  float detail = .5;
  if (bodyPixels > 60.) detail += smoothstep(60.,210.,bodyPixels)*(noise(uv*183.+offset)-.5);
  float density = weatherFront + .24*wind + .18*(wisp-.5) + .13*(detail-.5);
  return smoothstep(.445,.86,density+.13*twist);
}

float frostLine(vec3 uv, float rock) {
  float edge = abs(uv.y) + .21*(rock-.5);
  return smoothstep(.965-ice,1.06-ice,edge)*smoothstep(0.,.04,ice);
}

// Broken ridges transition from forested foothills to exposed rock.
// Sample both sides of each ridge in body space for fine relief that
// remains fixed to the geography as the globe turns.
vec3 earthLand(vec3 uv, vec3 offset, float height, float grain) {
  float moisture = clouds(uv*9.-offset);
  vec3 p = uv*36.+offset + 2.4*moisture + .45*(grain-.5);
  float slope = noise(p)-.5;
  float ridge = 1.-smoothstep(.0,.24,abs(slope));
  float high = smoothstep(.04,.24,height+.17*(grain-.5));
  float rock = high*(.32+.68*ridge);
  float dry = 1.-smoothstep(.23,.52,moisture);
  vec3 forest = mix(vec3(.108,.175,.16),vec3(.23,.258,.184),dry);
  vec3 soil = mix(forest,vec3(.325,.265,.205),rock);
  float shade = abs(noise(p+vec3(.18,.12,-.10))-.5)-abs(slope);
  soil *= .87+.30*grain + high*1.9*shade;
  float beach = 1.-smoothstep(.0,.023,height);
  return mix(soil,vec3(.38,.31,.23),.54*beach);
}

vec3 oceans(vec3 uv,vec3 offset) {
  // Fade subpixel shoreline detail before it shimmers as the planet rotates.
  float fine = smoothstep(42.,190.,bodyPixels);
  float coast = clouds(uv*5.+offset);
  float terrain = coast + .18*(noise(uv*38.-offset)-.5);
  vec3 colour = base*(.78+.44*coast);
  if (surface != kWater) {
    float grain = .5;
    if (fine > 0.) grain += fine*(clouds(uv*57.+offset)-.5);
    terrain += .17*(grain-.5);
    float height = terrain - (.56 + .09*(fract(seed*1.92)-.5));
    if (surface == kEarth) {
      float shelf = smoothstep(-.075,.01,height);
      colour += vec3(.012,.036,.042)*(1.+shelf);
    }
    if (height > -.008) {
      vec3 soil;
      if (surface == kEarth) {
        soil = earthLand(uv,offset,height,grain);
      } else {
        float upland = clouds(uv*13.-offset);
        soil = vec3(.48,.37,.31)*(.56+.63*upland+.26*grain);
        soil += vec3(.07,.05,.04)*(1.-smoothstep(.0,.06,height));
      }
      colour = mix(colour,soil,smoothstep(-.008,.008,height));
    }
  }
  if (surface == kBareAmmonia) return colour;
  float frost = frostLine(uv,terrain);
  frost *= .78+.36*terrain;
  float storm = weather(uv,offset);
  vec3 cloudTop = vec3(.66,.68,.71) + .48*(base-vec3(.10,.15,.21));
  if (surface == kAmmonia) cloudTop=vec3(.63,.61,.62);
  return mix(colour,cloudTop,max(.88*frost,.84*storm));
}

vec3 frozenGround(vec3 uv,vec3 offset) {
  float terrain = clouds(uv*4.+offset);
  float grain = clouds(uv*28.-offset);
  float crust = terrain+.39*(grain-.5)+.09*(noise(uv*93.+offset)-.5);
  float exposure = fract(seed*3.);
  vec3 colour;
  if (surface == kIce) {
    float edge = .17+.42*exposure*exposure;
    vec3 bedrock = vec3(.51,.43,.38)*(.72+.5*terrain);
    colour = mix(bedrock,base,smoothstep(edge-.13,edge+.11,crust));
    // Hairline boundaries between the blocks of pale ice.
    float fissure = abs(crust-.485);
    colour -= .043*(1.-smoothstep(0.,.018,fissure));
  } else {
    float edge = .47+.19*exposure;
    float frozen = max(frostLine(uv,crust),smoothstep(edge-.1,edge+.11,crust));
    colour = mix(base,vec3(.84,.80,.76),frozen);
  }
  return colour*(.83+.14*terrain+.20*grain);
}

vec3 minerals(vec3 uv, vec3 offset) {
  vec3 p = uv*6.+offset;
  float rock = clouds(p);
  float grit = noise(uv*89.-offset);
  float ore = clouds(p*4. + rock);
  vec3 colour = base*(.55+.47*rock+.36*ore+.07*grit);
  if (surface == kSulphur) {
    // Iron and sulphur deposits on ochre volcanic terrain.
    colour += vec3(.20,.22,.26)*smoothstep(.48,.72,rock+.32*(ore-.5));
    colour -= vec3(.34,.34,.23)*smoothstep(.59,.87,ore+.18*(rock-.5));
  } else if (surface == kMetal) {
    colour += vec3(.16,.18,.24)*smoothstep(.62,.83,ore+.17*(grit-.5));
  } else {
    colour += vec3(.075,.015,-.03)*smoothstep(.48,.68,ore);
    vec3 cell = uv*7.+offset;
    float h = hash(floor(cell));
    vec3 delta = fract(cell)-.5+.34*(vec3(hash(floor(cell)-3.4),hash(floor(cell)+7.1),hash(floor(cell)+1.8))-.5);
    float rim = length(delta)/(.025+.225*h*h);
    colour *= 1.-.10*(1.-smoothstep(.70,1.,rim))
             +.17*(1.-smoothstep(.06,.27,abs(rim-1.)))*clamp(10.*delta.x,-1.,1.);
  }
  return colour;
}

vec3 overcast(vec3 uv,vec3 offset) {
  float low = noise(uv*4.-offset);
  float veil = clouds(uv*vec3(5.,10.,5.)+offset+1.6*low);
  if (surface == kBrokenCloud) {
    // Patchy weather over darker high metal content and rocky worlds.
    float cloud = max(weather(uv,offset),frostLine(uv,veil));
    return mix(base*(.55+.85*veil),vec3(.78,.76,.76),.65*cloud);
  }
  float gaps = clouds(uv*21.-offset+veil);
  float amount = surface == kCalmWater ? .25 : .47;
  vec3 colour = base*(1.+amount*(veil-.5)+.12*(gaps-.5)+.30*(low-.5));
  if (surface == kVapour) {
    colour -= .17*smoothstep(.70,.87,gaps+.35*(veil-.5));
  }
  return colour;
}

vec3 surfaceColour(vec3 normal, float z, float daylight) {
  if (surface == kBlackHole) return base;
  vec2 axis = vec2(cos(angle),sin(angle));
  float x = dot(normal.xy,axis);
  float up = dot(normal.xy,vec2(axis.y,-axis.x));
  float y = up*cos(latitude) + normal.z*sin(latitude);
  float depth = normal.z*cos(latitude) - up*sin(latitude);
  float c = cos(longitude), s = sin(longitude);
  vec3 uv = vec3(c*x+s*depth, y, c*depth-s*x);
  vec3 offset = vec3(seed, seed*.63, seed*.31);
  float limb = pow(1.0-z, 3.0);
  vec3 color = base;

  if (surface == kStar || surface >= kBandedTauri) {
    color = photosphere(uv,offset,limb);
  } else if (surface == kCompact) {
    color *= 1.0-.09*limb;
  } else if (surface == kBands) {
    color = belts(uv,offset);
  } else if (surface <= kBareAmmonia) {
    color = oceans(uv,offset);
  } else if (surface == kLava) {
    return clamp(volcanicSurface(uv,offset,z,daylight),0.0,1.0);
  } else if (surface <= kRockyIce) {
    color = frozenGround(uv,offset);
  } else if (surface <= kSulphur) {
    color = minerals(uv,offset);
  } else {
    color = overcast(uv,offset);
  }
  // Keep the diagram concentric with the atmosphere. Directional lighting
  // is applied separately by the Orrery.
  color *= 1.0 - diagram * (.16*(1.0-z) + .29*limb);
  return clamp(color,0.0,1.0) * daylight;
}
