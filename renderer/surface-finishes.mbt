///|
// Project the reflected ray onto the walls of the room in which the panorama
// was captured. Fade back to the ordinary material outside that volume.
let room_reflection : String =
  #| uniform vec3 probeCenter, probeMin, probeMax;
  #| uniform float wetness;
  #| vec4 roomReflection(vec3 ray) {
  #|   vec3 edge = min(apertureWorld-probeMin, probeMax-apertureWorld);
  #|   float coverage = smoothstep(-0.8,1.3,min(edge.x,edge.z)) *
  #|                    smoothstep(-1.0,0.0,edge.y);
  #|   vec3 walls = mix(probeMin,probeMax,step(vec3(0.0),ray));
  #|   vec3 travel = (walls-apertureWorld) / (max(abs(ray),vec3(0.0001))*mix(vec3(-1.0),vec3(1.0),step(vec3(0.0),ray)));
  #|   float hit = max(0.0,min(travel.x,min(travel.y,travel.z)));
  #|   vec3 sampleDir = normalize(apertureWorld+ray*hit-probeCenter);
  #|   vec2 uv = vec2(atan(sampleDir.z,sampleDir.x)*0.15915494+0.5,asin(clamp(sampleDir.y,-1.0,1.0))*0.31830989+0.5);
  #|   return vec4(texture2D(emissiveMap,uv).rgb,coverage);
  #| }

///|
let wet_floor : String =
  #| vec3 eye = isOrthographic ? -vec3(viewMatrix[0][2],viewMatrix[1][2],viewMatrix[2][2]) : normalize(apertureWorld-cameraPosition);
  #| vec2 uv = apertureWorld.xz;
  #| float wear = sin(uv.x*.48+sin(uv.y*.77))*sin(uv.y*.69-uv.x*.07);
  #| float film = mix(0.18,1.0,smoothstep(-0.45,0.39,wear));
  #| vec3 reflected = reflect(eye,normalize(vec3(0.014*sin(uv.x*1.3),1.0,0.012*cos(uv.y*1.4))));
  #| vec4 bay = roomReflection(reflected);
  #| float fresnel = 0.10+0.90*pow(1.0-abs(eye.y),2.0);
  #| outgoingLight = mix(outgoingLight,bay.rgb*1.6,film*wetness*fresnel*bay.a);

///|
let canal_reflection : String =
  #| vec3 eye = isOrthographic ? -vec3(viewMatrix[0][2],viewMatrix[1][2],viewMatrix[2][2]) : normalize(apertureWorld-cameraPosition);
  #| vec2 flow = canalFlow(apertureWorld);
  #| vec2 p = apertureWorld.xz - flow*waterTime*.55;
  #| float swell = sin(dot(p,vec2(.72,.40))+waterTime*.93);
  #| float crossWave = cos(dot(p,vec2(-.33,1.21))-waterTime*1.14);
  #| float capillary = sin(dot(p,vec2(2.86,2.29))+crossWave*1.6-waterTime*1.63);
  #| float nearDetail = 1.0-smoothstep(18.0,65.0,distance(apertureWorld,cameraPosition));
  #| vec3 waterNormal = normalize(vec3(.017*swell+.008*capillary*nearDetail,1.0,.021*crossWave-.009*capillary*nearDetail));
  #| vec3 ray = reflect(eye,waterNormal);
  #| vec4 shore = roomReflection(ray);
  #| vec2 skyUv = vec2(atan(ray.z,ray.x)*.15915494+.5,asin(clamp(ray.y,-1.0,1.0))*.31830989+.5);
  #| vec3 skySample = mix(texture2D(map,skyUv).rgb, ghibliSkyLight(normalize(vec3(ray.x,abs(ray.y)+0.16,ray.z)), waterTime), ghibliExposure);
  #| vec3 sceneLight = mix(skySample, shore.rgb, shore.a * (1.0 - ghibliExposure));
  #| float fresnel = .074+.86*pow(1.0-max(0.0,dot(-eye,waterNormal)),2.1);
  #| vec3 darkWater = mix(vec3(.018,.061,.064),vec3(.045,.13,.113),.5+.5*swell*crossWave);
  #| // Multi-layer Studio Ghibli gouache water: see-through viridian-emerald bed patches + turquoise-cerulean bands
  #| vec2 ribbonUv = vec2(p.x * 0.32, p.y * 0.11);
  #| float bedNoise = ghibliFbm(ribbonUv * 1.35 + vec2(3.1, -1.7));
  #| float weedPatch = smoothstep(0.47, 0.56, ghibliFbm(p * 0.16 - vec2(1.4, 2.8)));
  #| float aquaBand = smoothstep(0.42, 0.54, bedNoise);
  #| vec3 deepEmerald = vec3(0.006, 0.20, 0.16);
  #| vec3 midTurquoise = vec3(0.022, 0.44, 0.48);
  #| vec3 brightCerulean = vec3(0.065, 0.60, 0.78);
  #| vec3 ghibliWater = mix(midTurquoise, brightCerulean, aquaBand);
  #| ghibliWater = mix(ghibliWater, deepEmerald, weedPatch * 0.72);
  #| vec2 canalHull = apertureWorld.xz - aperturePlayer.xz;
  #| vec2 canalBow = vec2(sin(hullHeading), cos(hullHeading));
  #| vec2 canalRight = vec2(canalBow.y, -canalBow.x);
  #| {
  #|   // Rippled inverted golden-ochre Tankle + red toolbox + teal pontoon + pier reflection on the water
  #|   vec2 reflHull = vec2(dot(canalHull, canalRight), dot(canalHull, canalBow)) + waterNormal.xz * 7.2;
  #|   if (ghibliExposure > 0.25 && abs(apertureWorld.y - aperturePlayer.y) < 0.75) {
  #|     float hullMask = (1.0 - smoothstep(0.92, 1.25, abs(reflHull.x))) *
  #|                      smoothstep(-4.3, -3.4, reflHull.y) * (1.0 - smoothstep(-0.75, -0.20, reflHull.y));
  #|     float pontoonMask = (1.0 - smoothstep(0.22, 0.40, abs(abs(reflHull.x) - 1.34))) *
  #|                         smoothstep(-3.9, -3.1, reflHull.y) * (1.0 - smoothstep(-0.85, -0.25, reflHull.y));
  #|     float boxMask = 1.0 - smoothstep(0.24, 0.44, length(reflHull - vec2(0.46, -1.65)));
  #|     vec3 tankRefl = mix(vec3(0.52, 0.30, 0.04), vec3(0.58, 0.06, 0.035), clamp(boxMask, 0.0, 1.0));
  #|     ghibliWater = mix(ghibliWater, vec3(0.04, 0.24, 0.26), pontoonMask * 0.76);
  #|     ghibliWater = mix(ghibliWater, tankRefl, hullMask * 0.80);
  #|     // Subtle rippled reflection of the timber pier & sage water tank on the right foreground water
  #|     vec2 pierDelta = apertureWorld.xz + waterNormal.xz * 6.5 - vec2(-126.5, 65.5);
  #|     float cylRefl = (1.0 - smoothstep(2.4, 3.6, abs(pierDelta.x + 1.5))) *
  #|                     smoothstep(-6.8, -5.2, pierDelta.y) * (1.0 - smoothstep(-0.5, 0.8, pierDelta.y));
  #|     ghibliWater = mix(ghibliWater, vec3(0.11, 0.28, 0.24), cylRefl * 0.42);
  #|   }
  #| }
  #| vec3 water = mix(darkWater, ghibliWater, ghibliExposure);
  #| float driftFoam = smoothstep(.69,.91,swell*.48 + crossWave*.34 + capillary*.18) * min(.30,length(flow)*.072);
  #| float behind = -dot(canalHull,canalBow)*sign(wakeSpeed), beam = abs(dot(canalHull,canalRight));
  #| float wake = smoothstep(.0,1.3,behind)*(1.0-smoothstep(2.5,8.0,behind));
  #| wake *= (1.0-smoothstep(.10,.62,abs(beam-1.6-behind*.24))) * smoothstep(.5,7.0,abs(wakeSpeed));
  #| wake *= (1.0-smoothstep(.25,.8,abs(apertureWorld.y-aperturePlayer.y)))*(.55+.28*capillary);
  #| // Crisp gouache white brush-stroke ripples around Tankle & slender horizontal water glints (no polka dots!)
  #| float hullDist = length(canalHull * vec2(0.86, 0.80)) + 0.16 * swell;
  #| float ring1 = (1.0 - smoothstep(0.0, 0.055, abs(hullDist - 2.05))) * smoothstep(-0.22, 0.28, sin(atan(canalHull.y, canalHull.x) * 2.0 + 0.8));
  #| float ring2 = (1.0 - smoothstep(0.0, 0.045, abs(hullDist - 3.10))) * smoothstep(-0.02, 0.42, cos(atan(canalHull.y, canalHull.x) * 3.0 - 0.5));
  #| float ribbonWave = sin(p.x * 1.85 + ghibliNoise(vec2(p.x * 0.35, p.y * 0.18)) * 3.4 + waterTime * 0.8);
  #| float ribbonBreak = ghibliNoise(vec2(p.x * 0.28 - 1.7, p.y * 0.12 + 2.3));
  #| float waveGlint = smoothstep(0.955, 0.985, ribbonWave) * smoothstep(0.56, 0.68, ribbonBreak) *
  #|                   (1.0 - smoothstep(12.0, 46.0, distance(apertureWorld, cameraPosition))) * 0.65;
  #| float ghibliFoam = clamp((ring1 + ring2 * 0.85) * (1.0 - smoothstep(0.25, 0.9, abs(apertureWorld.y - aperturePlayer.y))) + waveGlint, 0.0, 0.92) * ghibliExposure;
  #| vec3 foamCol = mix(vec3(.50,.65,.58), vec3(0.96, 1.0, 0.98), ghibliExposure);
  #| outgoingLight = mix(mix(water,sceneLight*mix(1.18,0.68,ghibliExposure),mix(fresnel,0.06+0.32*fresnel,ghibliExposure)),foamCol,clamp(driftFoam+wake+ghibliFoam,0.0,.92));

///|
let steam_fragment : String =
  #| float plumeNoise(vec2 p) {
  #|   vec2 cell=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
  #|   vec4 q=dot(cell,vec2(127.1,311.7))+vec4(0,127.1,311.7,438.8);
  #|   vec4 n=fract(sin(q)*43758.5453);
  #|   return mix(mix(n.x,n.y,f.x),mix(n.z,n.w,f.x),f.y);
  #| }

///|
let steam_alpha : String =
  #| float h=plumeUv.y;
  #| vec2 flow=vec2(plumeUv.x*3.0,h*5.0-waterTime*.68);
  #| float noise=plumeNoise(flow)*.64+plumeNoise(flow*2.13)*.36;
  #| float axis=plumeUv.x-.5-.14*sin(4.0*h-waterTime*.64)*h;
  #| float width=.045+.42*h;
  #| float density=(1.0-smoothstep(width*.25,width,abs(axis)))*smoothstep(0.0,.13,h)*(1.0-smoothstep(.28,1.0,h));
  #| diffuseColor.a *= density*smoothstep(.19,.79,noise)*.85;
  #| diffuseColor.rgb = vec3(.72,.75,.70);
