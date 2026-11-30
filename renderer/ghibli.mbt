///|
/// Remove flat opaque ceiling lids in BatchedMesh shadow & colour passes over
/// surface conservatory & skylight halls so directional sunlight casts crisp shadows.
fn ghibli_open_roof(
  box : @m3.Box3,
  center : @m3.Vector3,
  finish : SurfaceFinish?,
) -> Bool {
  let dy = box.max.y - box.min.y
  if center.x >= -48.0 &&
    center.x <= 18.0 &&
    center.z >= 72.0 &&
    center.z <= 100.0 &&
    box.min.y >= 4.2 &&
    dy < 4.2 &&
    !(finish is Some(Ironwork)) {
    return true
  }
  if box.max.x >= -168.0 &&
    box.min.x <= 35.0 &&
    box.max.z >= 43.4 &&
    box.min.z <= 118.0 &&
    box.min.y >= 7.8 &&
    dy < 6.0 {
    return true
  }
  false
}

///|
/// Fragment-level sky opening for merged district roof slabs over surface
/// skylight & conservatory halls (gated on ghibliExposure so 0 restores ceilings).
let ghibli_roof_cut_glsl : String =
  #| if (ghibliExposure > 0.25) {
  #|   if (apertureWorld.y > 8.06 &&
  #|       apertureWorld.x > -172.0 && apertureWorld.x < -56.0 &&
  #|       apertureWorld.z > 43.35 && apertureWorld.z < 122.0) discard;
  #|   if (apertureWorld.y > 6.85 &&
  #|       apertureWorld.x > -46.5 && apertureWorld.x < 14.5 &&
  #|       apertureWorld.z > 73.6 && apertureWorld.z < 98.4) discard;
  #|   if (apertureWorld.x > -15.6 && apertureWorld.x < -13.6 &&
  #|       apertureWorld.z > 79.7 && apertureWorld.z < 92.3 &&
  #|       apertureWorld.y > 3.65) discard;
  #| }

///|
/// Bold, sun-drenched morning window & skylight light patches in Old Repair Room.
let awakening_daylight_glsl : String =
  #| #ifdef STANDARD
  #| vec3 awkEdge = min(apertureWorld - vec3(-46.0, -8.6, 73.5), vec3(14.5, 8.2, 98.5) - apertureWorld);
  #| if (ghibliExposure > 0.25 && all(greaterThan(awkEdge, vec3(0.0)))) {
  #|   vec3 awkN = normalize((vec4(geometryNormal, 0.0) * viewMatrix).xyz);
  #|   float roomFade = smoothstep(0.0, 1.2, min(awkEdge.x, awkEdge.z)) * ghibliExposure;
  #|   float floorOnly = smoothstep(0.45, 0.85, awkN.y);
  #|   // Crisp rectangular morning window patch on the left floor (from window at z = 98)
  #|   float winX = smoothstep(-2.4, -2.0, apertureWorld.x) * (1.0 - smoothstep(5.4, 5.9, apertureWorld.x));
  #|   float winZ = smoothstep(90.4, 90.85, apertureWorld.z) * (1.0 - smoothstep(96.3, 96.7, apertureWorld.z));
  #|   float winMullion = smoothstep(0.10, 0.22, abs(apertureWorld.x - 1.55));
  #|   float leftFloorPatch = winX * winZ * (0.35 + 0.65 * winMullion) * floorOnly;
  #|   // Skylight sun-rectangles along the central -01- corridor & workshop apron
  #|   vec2 skyFloor = apertureWorld.xz + (apertureWorld.y + 8.0) * vec2(0.08, 0.28);
  #|   float corridorSky = smoothstep(-40.5, -39.0, skyFloor.x) * (1.0 - smoothstep(4.8, 5.8, skyFloor.x)) *
  #|                       smoothstep(80.2, 81.0, skyFloor.y) * (1.0 - smoothstep(89.6, 90.4, skyFloor.y));
  #|   float rafterBar = smoothstep(0.16, 0.34, abs(fract((skyFloor.x + 2.0) / 6.5 + 0.5) - 0.5) * 6.5);
  #|   float wallWarmth = (1.0 - floorOnly) * smoothstep(-4.2, 2.5, apertureWorld.y) * 0.28;
  #|   float sunMask = clamp(leftFloorPatch * 1.45 + corridorSky * rafterBar * (floorOnly * 1.18 + wallWarmth), 0.0, 1.50) * roomFade;
  #|   if (sunMask > 0.001) {
  #|     IncidentLight morningSun;
  #|     morningSun.direction = normalize(mat3(viewMatrix) * vec3(0.16, 0.78, -0.60));
  #|     morningSun.color = vec3(6.2, 4.7, 2.3) * sunMask;
  #|     morningSun.visible = true;
  #|     RE_Direct(morningSun, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight);
  #|   }
  #| }
  #| #endif

///|
/// Electric Studio Ghibli cerulean sky + crisp, sculpted snow-white cumulus clouds.
let ghibli_sky_glsl : String =
  #| float ghibliHash(vec2 p) {
  #|   return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
  #| }
  #| float ghibliNoise(vec2 p) {
  #|   vec2 i = floor(p), f = fract(p);
  #|   f = f * f * (3.0 - 2.0 * f);
  #|   return mix(
  #|     mix(ghibliHash(i), ghibliHash(i + vec2(1.0, 0.0)), f.x),
  #|     mix(ghibliHash(i + vec2(0.0, 1.0)), ghibliHash(i + vec2(1.0, 1.0)), f.x),
  #|     f.y
  #|   );
  #| }
  #| float ghibliFbm(vec2 p) {
  #|   float v = 0.0, a = 0.50;
  #|   mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
  #|   for (int i = 0; i < 5; i++) {
  #|     v += a * ghibliNoise(p);
  #|     p = rot * p * 2.04 + vec2(13.7, 7.3);
  #|     a *= 0.50;
  #|   }
  #|   return v;
  #| }
  #| vec3 ghibliSkyLight(vec3 ray, float t) {
  #|   float h = clamp(ray.y, -0.05, 1.0);
  #|   // Vivid saturated Laputa cerulean-cobalt sky gradient (linear RGB)
  #|   vec3 zenith = vec3(0.008, 0.16, 0.82);
  #|   vec3 midSky = vec3(0.024, 0.36, 0.96);
  #|   vec3 horizon = vec3(0.18, 0.62, 0.98);
  #|   vec3 sky = mix(horizon, midSky, smoothstep(-0.01, 0.12, h));
  #|   sky = mix(sky, zenith, smoothstep(0.12, 0.36, h));
  #|   if (h > 0.005 && h < 0.34) {
  #|     // Sculpted hero cumulus cloudhead on right-center horizon + low horizon puffs, leaving upper vault rich blue!
  #|     vec2 proj = ray.xz / (h + 0.24);
  #|     vec2 uvSky = proj * 0.85 + vec2(1.55 + t * 0.003, -0.45);
  #|     float lobes = ghibliFbm(uvSky * 1.55 + vec2(3.1, -1.7));
  #|     float florets = ghibliFbm(uvSky * 3.6 + vec2(-2.4, 5.1));
  #|     // Towering Ghibli thunderhead centered right-of-center above the limestone wall (ray along +X, slight +Z)
  #|     float az = atan(ray.z, ray.x);
  #|     float heroTower = exp(-pow((az - 0.34) * 3.6, 2.0)) * (1.0 - smoothstep(0.14, 0.29, h)) * 0.34;
  #|     float horizonBand = (1.0 - smoothstep(0.04, 0.15, h)) * 0.22;
  #|     float awkCloud = exp(-pow((az - 3.05) * 2.8, 2.0)) * (1.0 - smoothstep(0.12, 0.26, h)) * 0.30;
  #|     float density = lobes * 0.52 + florets * 0.18 + heroTower + horizonBand + awkCloud;
  #|     float cloudMask = smoothstep(0.50, 0.545, density) * smoothstep(0.008, 0.045, h);
  #|     float lightSample = ghibliFbm((uvSky + vec2(-0.18, 0.24)) * 1.85);
  #|     float shelf = smoothstep(0.32, 0.44, lightSample + h * 0.65);
  #|     vec3 cloudShadow = vec3(0.38, 0.62, 0.94);
  #|     vec3 cloudLit = vec3(1.14, 1.12, 1.05);
  #|     sky = mix(sky, mix(cloudShadow, cloudLit, shelf), cloudMask);
  #|   }
  #|   return sky;
  #| }

///|
/// Unified Studio Ghibli Gouache Cel-Shader + Albedo Remapper shared across ALL
/// scenes in the game (driven by Settings uniforms: ghibliExposure, ghibliShadowCool).
fn ghibli_gouache_glsl(finish : SurfaceFinish?) -> String {
  let kind_code = match finish {
    Some(Paving | Apron | SignalDeck) => "1"
    Some(Ironwork) => "2"
    _ => "0"
  }
  "const int ghibliKind = " +
  kind_code +
  ";\n" +
  (
    #| #ifdef STANDARD
    #| if (ghibliExposure > 0.005) {
    #|   vec3 worldN = normalize((vec4(geometryNormal, 0.0) * viewMatrix).xyz);
    #|   float rawLuma = dot(diffuseColor.rgb, vec3(0.299, 0.587, 0.114));
    #|   float grain = clamp((rawLuma - 0.11) / max(0.07, rawLuma + 0.09), -0.26, 0.26);
    #|
    #|   vec3 gouache = diffuseColor.rgb * 1.5;
    #|   float redness = diffuseColor.r / max(0.015, (diffuseColor.g + diffuseColor.b) * 0.5);
    #|   float tealness = (diffuseColor.g + diffuseColor.b * 0.85) / max(0.015, diffuseColor.r * 1.55);
    #|
    #|   if (ghibliKind == 1 || (ghibliKind == 0 && worldN.y > 0.78)) {
    #|     // Unified sunlit ochre-sandstone floors & walkways (preserving subtle local material tint)
    #|     gouache = mix(diffuseColor.rgb * 2.25, vec3(0.49, 0.35, 0.19), 0.62) * (1.0 + 0.26 * grain);
    #|   } else if (ghibliKind == 2 || (tealness > 1.16 && rawLuma < 0.38)) {
    #|     // Painted celadon-sage & teal ironwork, trusses, machinery, and cabinets
    #|     gouache = mix(diffuseColor.rgb * 2.25, vec3(0.15, 0.40, 0.35), 0.50) * (1.0 + 0.22 * grain);
    #|   } else if (worldN.y < -0.55) {
    #|     // Viaduct, bridge & ceiling soffits: clean pale stone so shadow band turns crisp periwinkle!
    #|     gouache = vec3(0.58, 0.56, 0.52) * (1.0 + 0.16 * grain);
    #|   } else if (redness > 1.40) {
    #|     // Warm sun-baked terracotta brickwork & furnace masonry
    #|     gouache = vec3(0.59, 0.175, 0.062) * (1.0 + 0.28 * grain);
    #|   } else if (rawLuma > 0.035) {
    #|     // Sun-bleached butter-ivory limestone, concrete, observatory stone & garden drums
    #|     gouache = mix(diffuseColor.rgb * 2.0, vec3(0.66, 0.57, 0.36), 0.68) * (1.0 + 0.38 * grain);
    #|   } else {
    #|     // Deep shaft basalt & dark trim lifted into readable indigo-slate gouache
    #|     gouache = vec3(0.15, 0.18, 0.25) * (1.0 + 0.20 * grain);
    #|   }
    #|
    #|   // Unified 2-band + highlight Studio Ghibli cel-shading across all regions
    #|   float directIllum = dot(reflectedLight.directDiffuse, vec3(0.3333)) / max(0.025, rawLuma);
    #|   float wallSun = max(0.0, dot(worldN, normalize(vec3(-0.74, 0.36, 0.56)))) * (1.0 - abs(worldN.y));
    #|   float topFill = max(0.0, worldN.y) * 0.14;
    #|   float lightLevel = max(directIllum * 0.66 + topFill, wallSun * 0.62);
    #|   float celBand = smoothstep(0.32, 0.46, lightLevel);
    #|   float hiBand = smoothstep(0.88, 1.20, lightLevel);
    #|
    #|   vec3 neutralShadow = gouache * 0.46;
    #|   vec3 coolShadow = mix(gouache * vec3(0.28, 0.44, 0.88), vec3(0.11, 0.22, 0.50), 0.44);
    #|   vec3 shadowCol = mix(neutralShadow, coolShadow, clamp(ghibliShadowCool, 0.0, 1.5));
    #|
    #|   vec3 localTint = clamp(reflectedLight.directDiffuse / max(0.16, rawLuma * 2.4), vec3(0.0), vec3(1.35));
    #|   vec3 litCol = gouache * mix(vec3(1.52, 1.28, 0.82), vec3(1.12) + localTint * 0.36, 0.30) + vec3(0.08, 0.06, 0.025) * hiBand;
    #|
    #|   vec3 celResult = mix(shadowCol, litCol, celBand) + totalEmissiveRadiance;
    #|   outgoingLight = mix(outgoingLight, celResult, ghibliExposure);
    #| }
    #| #endif
  )
}

///|
priv struct Mote {
  origin : @sim.Vec3
  phase : Double
  radius : Double
  speed : Double
  scale : Double
}

///|
priv struct GhibliScenery {
  root : @core.Object3D
  motes_mesh : @core.Object3D
  mote_data : Array[Mote]
  pose : @core.Object3D
}

///|
priv struct StaticPlacer {
  items : Array[(@m3.Matrix4, Int32)]
  pose : @core.Object3D
}

///|
fn StaticPlacer::new() -> StaticPlacer {
  { items: [], pose: @core.Object3D::new(), }
}

///|
fn StaticPlacer::add(
  self : StaticPlacer,
  x : Double,
  y : Double,
  z : Double,
  sx : Double,
  sy : Double,
  sz : Double,
  rx~ : Double = 0,
  ry~ : Double = 0,
  rz~ : Double = 0,
  hue : Int32,
) -> Unit {
  self.pose.position.set(x, y, z) |> ignore
  self.pose.rotation.set(rx, ry, rz) |> ignore
  self.pose.scale.set(sx, sy, sz) |> ignore
  self.pose.update_matrix()
  self.items.push((self.pose.matrix.clone(), hue))
}

///|
fn StaticPlacer::add_segment(
  self : StaticPlacer,
  a : @sim.Vec3,
  b : @sim.Vec3,
  thickness : Double,
  height : Double,
  hue : Int32,
) -> Unit {
  let mid = a.lerp(b, 0.5)
  self.pose.position.set(mid.x, mid.y, mid.z) |> ignore
  self.pose.scale.set(thickness, height, a.distance(b) + 0.08) |> ignore
  self.pose.look_at(@m3.Vector3::new(b.x, b.y, b.z))
  self.pose.update_matrix()
  self.items.push((self.pose.matrix.clone(), hue))
}

///|
fn StaticPlacer::build(
  self : StaticPlacer,
  scene : @core.Object3D,
  geometry : @core.BufferGeometry,
  material : @core.Material,
  cast_shadow~ : Bool = false,
  receive_shadow~ : Bool = true,
) -> Unit {
  if self.items.is_empty() {
    return
  }
  let mesh = @core.InstancedMesh::new(
    geometry~,
    material=Single(material),
    self.items.length(),
  )
  mesh.cast_shadow = cast_shadow
  mesh.receive_shadow = receive_shadow
  mesh.frustum_culled = false
  let tint = @m3.Color::from_hex(0xffffff)
  for i, (matrix, hue) in self.items {
    mesh.set_matrix_at(i, matrix).set_color_at(i, tint.set_hex(hue)) |> ignore
  }
  if mesh.kind is Mesh(m) && m.kind is InstancedMesh(data) {
    data.instance_matrix.set_needs_update(true)
    if data.instance_color is Some(c) {
      c.set_needs_update(true)
    }
  }
  scene.add(mesh) |> ignore
}

///|
/// Volumetric Spherized-Normal Studio Ghibli Bush & Ivy Canopy Shader:
/// Displaces icosahedron vertices into organic leafy lobes and shades them with
/// 3 crisp gouache brush bands (lime-chartreuse crown -> meadow green -> viridian-blue shadow).
fn ghibli_canopy_material() -> @core.Material {
  let mat = @core.ShaderMaterial::new()
  mat.vertex_shader = Some(
    (
      #|varying vec3 vDomeNormal;
      #|varying vec3 vWorldPos;
      #|varying vec3 vTint;
      #|void main() {
      #|  vTint = instanceColor;
      #|  // Organic bumpy leaf-cluster silhouette displacement
      #|  vec3 n = normalize(position);
      #|  float lobe = sin(n.x * 5.0 + n.y * 3.0) * cos(n.z * 5.0 - n.y * 4.0);
      #|  vec3 displaced = position * (1.0 + 0.18 * lobe);
      #|  vec4 wp = modelMatrix * instanceMatrix * vec4(displaced, 1.0);
      #|  vWorldPos = wp.xyz;
      #|  vDomeNormal = normalize(mat3(modelMatrix) * mat3(instanceMatrix) * n);
      #|  gl_Position = projectionMatrix * viewMatrix * wp;
      #|}
    ),
  )
  mat.fragment_shader = Some(
    (
      #|varying vec3 vDomeNormal;
      #|varying vec3 vWorldPos;
      #|varying vec3 vTint;
      #|float bushHash(vec2 p) {
      #|  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
      #|}
      #|float bushNoise(vec2 p) {
      #|  vec2 i = floor(p), f = fract(p);
      #|  f = f * f * (3.0 - 2.0 * f);
      #|  return mix(
      #|    mix(bushHash(i), bushHash(i + vec2(1.0, 0.0)), f.x),
      #|    mix(bushHash(i + vec2(0.0, 1.0)), bushHash(i + vec2(1.0, 1.0)), f.x),
      #|    f.y
      #|  );
      #|}
      #|void main() {
      #|  vec3 n = normalize(vDomeNormal);
      #|  vec3 sunDir = normalize(vec3(-0.35, 0.78, 0.52));
      #|  // Painterly leaf-dab breakup across the dome normal
      #|  float dabs = bushNoise(vWorldPos.xy * 2.6 + vWorldPos.zy * 2.1) * 0.65 +
      #|               bushNoise(vWorldPos.xz * 5.4 - vWorldPos.y * 3.8) * 0.35;
      #|  float shade = dot(n, sunDir) * 0.5 + 0.5 + (dabs - 0.5) * 0.34;
      #|  // Crisp 3-step Studio Ghibli gouache foliage palette (linear RGB)
      #|  vec3 deepViridian = vec3(0.016, 0.115, 0.088);
      #|  vec3 midMeadow = vTint * vec3(0.18, 0.54, 0.09);
      #|  vec3 sunlitChartreuse = vec3(0.36, 0.74, 0.075);
      #|  vec3 col = mix(deepViridian, midMeadow, smoothstep(0.34, 0.46, shade));
      #|  col = mix(col, sunlitChartreuse, smoothstep(0.66, 0.78, shade));
      #|  gl_FragColor = vec4(col, 1.0);
      #|}
    ),
  )
  mat
}

///|
/// Gouache cel-shaded conservatory ironwork & warm timber material.
fn ghibli_prop_material() -> @core.Material {
  let mat = @core.ShaderMaterial::new()
  mat.vertex_shader = Some(
    (
      #|varying vec3 vWorldN;
      #|varying vec3 vTint;
      #|void main() {
      #|  vTint = instanceColor;
      #|  vec4 wp = modelMatrix * instanceMatrix * vec4(position, 1.0);
      #|  if (wp.x < -66.0 && cameraPosition.x > -45.0) {
      #|    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
      #|    vWorldN = vec3(0.0, 1.0, 0.0);
      #|    return;
      #|  }
      #|  vWorldN = normalize(mat3(modelMatrix) * mat3(instanceMatrix) * normal);
      #|  gl_Position = projectionMatrix * viewMatrix * wp;
      #|}
    ),
  )
  mat.fragment_shader = Some(
    (
      #|varying vec3 vWorldN;
      #|varying vec3 vTint;
      #|void main() {
      #|  vec3 n = normalize(vWorldN);
      #|  float sun = dot(n, normalize(vec3(-0.35, 0.78, 0.52))) * 0.5 + 0.5;
      #|  float band = smoothstep(0.42, 0.56, sun);
      #|  vec3 shadow = mix(vTint * vec3(0.34, 0.48, 0.82), vec3(0.10, 0.20, 0.44), 0.30);
      #|  vec3 lit = vTint * vec3(1.22, 1.16, 0.98);
      #|  gl_FragColor = vec4(mix(shadow, lit, band), 1.0);
      #|}
    ),
  )
  mat
}

///|
/// Alpha-cutout painted Ghibli arching fern frond material for close-up window sills.
fn ghibli_fern_material() -> @core.Material {
  let mat = @core.ShaderMaterial::new()
  mat.side = @core.DoubleSide
  mat.vertex_shader = Some(
    (
      #|varying vec2 vUv;
      #|varying vec3 vTint;
      #|void main() {
      #|  vUv = uv;
      #|  vTint = instanceColor;
      #|  gl_Position = projectionMatrix * modelViewMatrix * instanceMatrix * vec4(position, 1.0);
      #|}
    ),
  )
  mat.fragment_shader = Some(
    (
      #|varying vec2 vUv;
      #|varying vec3 vTint;
      #|void main() {
      #|  float x = (vUv.x - 0.5) * 2.0;
      #|  float y = vUv.y;
      #|  float bend = x - 0.18 * y * y;
      #|  float width = (1.0 - y * 0.80) * smoothstep(0.0, 0.12, y) * 0.76;
      #|  float pinna = 0.68 + 0.32 * sin(y * 34.0 - abs(bend) * 12.0);
      #|  if (abs(bend) > width * pinna || y > 0.98) discard;
      #|  float lit = step(0.38, y + 0.25 * exp(-abs(bend) * 18.0));
      #|  vec3 shadowCol = vec3(0.025, 0.18, 0.09);
      #|  vec3 brightCol = mix(vTint * vec3(0.22, 0.58, 0.09), vec3(0.42, 0.78, 0.08), y);
      #|  gl_FragColor = vec4(mix(shadowCol, brightCol, lit), 1.0);
      #|}
    ),
  )
  mat
}

///|
fn GhibliScenery::new(scene : @core.Object3D) -> GhibliScenery {
  let root = @core.Group::new()
  scene.add(root) |> ignore
  let canopy = StaticPlacer::new()
  let fern_sprays = StaticPlacer::new()
  let props = StaticPlacer::new()
  let blossoms = StaticPlacer::new()

  let leaf_tints = [0x6fd448, 0x5bc43e, 0x84de52, 0x4db038]
  let flower_hues = [0xfff4a8, 0xff9ebe, 0xffffff]

  fn hash01(seed : Double) -> Double {
    let s = @math.sin(seed * 127.1 + 311.7) * 43758.5453
    s - @math.floor(s)
  }

  // Helper: build an asymmetrical, natural volumetric Ghibli ivy/bush cascade!
  fn add_vine_cascade(
    cx : Double,
    top_y : Double,
    cz : Double,
    width : Double,
    drop : Double,
    along_z : Bool,
    seed : Double,
  ) -> Unit {
    // Broad fluffy crown pillow along the wall crest
    let crown_n = 4 + (hash01(seed) * 3.0).to_int()
    for i in 0..<crown_n {
      let u = (i.to_double() / (crown_n - 1).to_double() - 0.5) * width
      let ox = if along_z {
        (hash01(seed + i.to_double()) - 0.5) * 0.6
      } else {
        u
      }
      let oz = if along_z {
        u
      } else {
        (hash01(seed + i.to_double()) - 0.5) * 0.6
      }
      let r = 0.85 + hash01(seed + i.to_double() * 2.1) * 0.65
      canopy.add(
        cx + ox,
        top_y + 0.15 + hash01(seed + i.to_double() * 3.0) * 0.35,
        cz + oz,
        r * 1.25,
        r * 0.92,
        r * 1.25,
        ry=seed + i.to_double(),
        leaf_tints[i % leaf_tints.length()],
      )
    }
    // Tapering triangular V-tendril of overlapping volumetric leaf puffs
    let steps = 3 + (drop * 1.35).to_int()
    for j in 1..<=steps {
      let t = j.to_double() / steps.to_double()
      let sway = @math.sin(t * 3.2 + seed) * 0.45 * (1.0 - t * 0.5)
      let ox = if along_z { -0.15 } else { sway }
      let oz = if along_z { sway } else { 0.15 }
      let r = (1.05 - t * 0.68) *
        (0.75 + hash01(seed + j.to_double() * 4.0) * 0.35)
      canopy.add(
        cx + ox,
        top_y - t * drop,
        cz + oz,
        r * 0.95,
        r * 1.08,
        r * 0.95,
        ry=seed * 1.7 + j.to_double(),
        leaf_tints[(j + 1) % leaf_tints.length()],
      )
      if j <= 2 && hash01(seed + j.to_double() * 7.0) > 0.55 {
        blossoms.add(
          cx + ox - (if along_z { 0.55 } else { 0.0 }),
          top_y - t * drop + 0.25,
          cz + oz,
          0.18,
          0.18,
          0.18,
          flower_hues[j % flower_hues.length()],
        )
      }
    }
  }

  // 1. SUNKEN GARDENS: Sweeping Barrel-Vault Conservatory Trusses!
  // Spanning ACROSS Z (z = 42.4..82.6) with crown y ≈ 19.2 so both curved haunches
  // and the arched glasshouse crown sweep visibly across the top of the viewport!
  let vault_xs = [-136.0, -123.0, -110.0, -97.0, -84.0, -71.0]
  let arch_segs = 24
  for x in vault_xs {
    for s in 0..<arch_segs {
      let t0 = s.to_double() / arch_segs.to_double()
      let t1 = (s + 1).to_double() / arch_segs.to_double()
      let z0 = 42.4 + 40.2 * t0
      let z1 = 42.4 + 40.2 * t1
      let y0 = 7.9 + 11.4 * @math.sin(t0 * @math.PI)
      let y1 = 7.9 + 11.4 * @math.sin(t1 * @math.PI)
      // Inner & outer curved Victorian iron arch chords + radial web struts
      props.add_segment(
        { x, y: y0, z: z0, },
        { x, y: y1, z: z1, },
        0.24,
        0.30,
        0xd6ece8,
      )
      let uy0 = 8.95 + 11.9 * @math.sin(t0 * @math.PI)
      let uy1 = 8.95 + 11.9 * @math.sin(t1 * @math.PI)
      props.add_segment(
        { x, y: uy0, z: z0, },
        { x, y: uy1, z: z1, },
        0.16,
        0.20,
        0xeaf6f4,
      )
      props.add_segment(
        { x, y: y0, z: z0, },
        { x, y: uy0, z: z0, },
        0.12,
        0.12,
        0xc2deda,
      )
    }
  }
  // Longitudinal glazing purlins running along X into perspective toward the rear wall
  for frac in [0.08, 0.16, 0.25, 0.35, 0.65, 0.75, 0.84, 0.92] {
    let pz = 42.4 + 40.2 * frac
    let py = 8.3 + 11.6 * @math.sin(frac * @math.PI)
    props.add_segment(
      { x: -144.0, y: py, z: pz, },
      { x: -68.0, y: py, z: pz, },
      0.13,
      0.15,
      0xdfefec,
    )
  }

  // 2. SUNKEN GARDENS: Natural Volumetric Ivy Cascades & Crest Hedgerows on the Limestone Wall (x = -68)
  add_vine_cascade(-68.3, 8.1, 47.5, 6.4, 7.2, true, 11.2)
  add_vine_cascade(-68.3, 8.1, 54.0, 5.2, 4.6, true, 23.7)
  add_vine_cascade(-68.3, 8.1, 62.5, 6.2, 6.8, true, 37.1)
  add_vine_cascade(-68.3, 8.1, 71.0, 5.4, 4.8, true, 51.4)
  add_vine_cascade(-68.3, 8.1, 79.5, 4.8, 3.6, true, 68.9)
  // Left viaduct parapet overhanging moss & bushes (z = 42.6, x = -142..-94)
  add_vine_cascade(-134.0, 8.0, 42.6, 4.6, 2.6, false, 104.5)
  add_vine_cascade(-121.0, 8.0, 42.6, 4.2, 3.1, false, 119.8)
  add_vine_cascade(-106.0, 8.0, 42.6, 4.8, 2.4, false, 135.2)

  // Lush mossy caps on the submerged masonry blocks in the basin
  for
    (mx, my, mz, mw) in [
      (-123.0, -3.95, 52.5, 1.15),
      (-139.8, -6.2, 45.2, 1.35),
      (-141.5, -7.75, 53.6, 0.95),
    ] {
    canopy.add(mx, my, mz, mw * 1.2, 0.48, mw, ry=mx, 0x6cd446)
    canopy.add(
      mx + 0.35,
      my + 0.12,
      mz - 0.2,
      mw * 0.75,
      0.42,
      mw * 0.75,
      0x84e052,
    )
  }

  // 3. SUNKEN GARDENS: Warm Timber Pier Decking, Bold Foreground Cattails & Lily Pads
  for i in 0..<15 {
    let pz = 67.8 + i.to_double() * 1.12
    props.add(
      -127.5,
      -7.86,
      pz,
      9.8,
      0.20,
      0.94,
      if i % 2 == 0 {
        0xd9a464
      } else {
        0xc48d4e
      },
    )
  }
  // Bold foreground-right & island-edge cattail clusters (matching right foreground of Ghibli concept!)
  let cattail_clumps = [
    (-143.5, 60.2, 1.25),
    (-142.2, 61.4, 1.35),
    (-132.2, 65.5, 1.15),
    (-130.4, 67.2, 1.20),
    (-128.2, 64.2, 1.05),
    (-125.0, 67.4, 1.15),
    (-121.5, 65.0, 1.05),
  ]
  for idx, (rx, rz, scale_h) in cattail_clumps {
    for b in 0..<9 {
      let seed = 400.0 + idx.to_double() * 13.0 + b.to_double() * 2.1
      let ox = rx + (hash01(seed) - 0.5) * 1.35
      let oz = rz + (hash01(seed + 1.0) - 0.5) * 1.35
      let h = (2.3 + hash01(seed + 2.0) * 1.4) * scale_h
      let tx = (hash01(seed + 3.0) - 0.5) * 0.24
      let tz = (hash01(seed + 4.0) - 0.5) * 0.24
      props.add(
        ox,
        -8.0 + h * 0.48,
        oz,
        0.075,
        h,
        0.075,
        rx=tx,
        rz=tz,
        0x4aa83c,
      )
      if b < 4 {
        props.add(
          ox + tz * h * 0.31,
          -8.0 + h * 0.78,
          oz - tx * h * 0.31,
          0.16,
          0.62 * scale_h,
          0.16,
          rx=tx,
          rz=tz,
          0x6e3b1e,
        )
      }
    }
  }
  // Floating emerald lily pads & lotus blossoms
  let lily_spots = [
    (-133.5, 61.6),
    (-131.8, 62.6),
    (-130.2, 60.8),
    (-128.4, 62.4),
    (-126.5, 61.5),
    (-124.2, 63.0),
    (-144.2, 58.6),
    (-142.8, 59.3),
  ]
  for i, (lx, lz) in lily_spots {
    let r = 0.50 + (i % 3).to_double() * 0.15
    props.add(
      lx,
      -7.93,
      lz,
      r,
      0.04,
      r,
      ry=i.to_double() * 1.1,
      if i % 2 == 0 {
        0x46b042
      } else {
        0x62c84e
      },
    )
    if i % 3 == 0 {
      blossoms.add(lx + 0.06, -7.84, lz - 0.04, 0.16, 0.18, 0.16, 0xfff8ea)
    }
  }

  // 4. OLD REPAIR ROOM (Scene 2): Crisp Painted Turquoise Skylight Rafters & Volumetric Greenery
  for rx in [-13.5, -7.0, 0.0, 7.0, 13.5] {
    props.add_segment(
      { x: rx, y: 6.9, z: 74.0, },
      { x: rx, y: 9.8, z: 86.0, },
      0.22,
      0.28,
      0x348e84,
    )
    props.add_segment(
      { x: rx, y: 9.8, z: 86.0, },
      { x: rx, y: 6.9, z: 98.0, },
      0.22,
      0.28,
      0x348e84,
    )
  }
  // Left sunny brick window sill (x = -5.4..1.8, y = -3.8, z = 97.8):
  // Plush volumetric moss pillows + arching pinnate fern fronds!
  for i in 0..<9 {
    let sx = -5.0 + i.to_double() * 0.82
    let r = 0.42 + (i % 3).to_double() * 0.12
    canopy.add(
      sx,
      -3.72,
      97.78,
      r * 1.35,
      r * 0.72,
      r * 0.95,
      ry=i.to_double(),
      leaf_tints[i % leaf_tints.length()],
    )
  }
  for cluster_x in [-4.2, -1.8, 0.6] {
    for f in 0..<7 {
      let fan = -0.92 + f.to_double() * 0.31
      let h = 1.05 + (f % 3).to_double() * 0.28
      fern_sprays.add(
        cluster_x + fan * 0.30,
        -3.68 + h * 0.36,
        97.62 - (1.0 - fan.abs()) * 0.16,
        0.50,
        h,
        1.0,
        rx=-0.38,
        ry=fan * 0.5,
        rz=-fan * 0.55,
        leaf_tints[(f + 1) % leaf_tints.length()],
      )
    }
  }
  // Subtle moss tufts tucked along the left floor pipe corner & window sill base
  for
    (mx, mz, mr) in [
      (-4.9, 97.32, 0.44),
      (-4.1, 97.38, 0.36),
      (-3.4, 97.42, 0.28),
      (1.6, 97.38, 0.34),
    ] {
    canopy.add(mx, -7.82, mz, mr * 1.45, mr * 0.58, mr, 0x62c644)
  }
  // Distant sunlit garden foliage visible far outside through the right courtyard opening
  add_vine_cascade(-26.0, 4.0, 58.5, 4.8, 3.2, false, 241.0)

  let blossom_mat = @core.MeshBasicMaterial::new()

  canopy.build(
    root,
    @geometries.IcosahedronGeometry::new(radius=0.72, detail=2),
    ghibli_canopy_material(),
  )
  fern_sprays.build(
    root,
    @geometries.PlaneGeometry::new(width=1.0, height=1.0),
    ghibli_fern_material(),
  )
  props.build(
    root,
    @geometries.BoxGeometry::new(width=1.0, height=1.0, depth=1.0),
    ghibli_prop_material(),
    cast_shadow=true,
  )
  blossoms.build(
    root,
    @geometries.DodecahedronGeometry::new(radius=0.65, detail=0),
    blossom_mat,
  )

  // 5. Golden Morning Sunbeam Shafts & Drifting Sparkling Pollen Motes
  let beams_mat = @core.ShaderMaterial::new()
  beams_mat.transparent = true
  beams_mat.depth_write = false
  beams_mat.side = @core.DoubleSide
  beams_mat.blending = @core.AdditiveBlending
  beams_mat.vertex_shader = Some(
    (
      #|varying vec2 vUv;
      #|varying float vViewFade;
      #|void main() {
      #|  vUv = uv;
      #|  vec4 mv = modelViewMatrix * instanceMatrix * vec4(position, 1.0);
      #|  vec3 n = normalize(normalMatrix * mat3(instanceMatrix) * normal);
      #|  vViewFade = pow(abs(dot(n, normalize(-mv.xyz))), 0.65);
      #|  gl_Position = projectionMatrix * mv;
      #|}
    ),
  )
  beams_mat.fragment_shader = Some(
    (
      #|varying vec2 vUv;
      #|varying float vViewFade;
      #|void main() {
      #|  float across = sin(vUv.x * 3.14159265);
      #|  float along = smoothstep(0.0, 0.22, vUv.y) * (1.0 - smoothstep(0.45, 1.0, vUv.y));
      #|  float alpha = across * across * along * vViewFade * 0.11;
      #|  gl_FragColor = vec4(vec3(1.0, 0.85, 0.42), alpha);
      #|}
    ),
  )
  let sunbeams = StaticPlacer::new()
  // Diagonal morning sunbeam planes from left window (+Z) & corridor skylight
  sunbeams.add(1.2, -3.2, 93.8, 4.6, 11.5, 1.0, rx=-0.56, ry=0.08, 0xffe7a0)
  sunbeams.add(-2.4, -3.4, 93.6, 3.8, 11.0, 1.0, rx=-0.56, ry=0.08, 0xffe7a0)
  for bx in [-17.5, -26.0, -34.5] {
    sunbeams.add(bx, -1.6, 86.2, 4.4, 13.5, 1.0, rx=-0.48, ry=0.12, 0xffe7a0)
  }
  sunbeams.build(
    root,
    @geometries.PlaneGeometry::new(width=1.0, height=1.0),
    beams_mat,
    cast_shadow=false,
    receive_shadow=false,
  )

  let mote_data : Array[Mote] = []
  for i in 0..<52 {
    let s = 700.0 + i.to_double() * 5.31
    let in_gardens = i >= 30
    let origin : @sim.Vec3 = if in_gardens {
      {
        x: -140.0 + hash01(s) * 44.0,
        y: -6.5 + hash01(s + 1.0) * 7.5,
        z: 48.0 + hash01(s + 2.0) * 32.0,
      }
    } else {
      {
        x: -36.0 + hash01(s) * 42.0,
        y: -6.8 + hash01(s + 1.0) * 8.0,
        z: 80.0 + hash01(s + 2.0) * 16.5,
      }
    }
    mote_data.push({
      origin,
      phase: hash01(s + 3.0) * 6.283,
      radius: 0.22 + hash01(s + 4.0) * 0.45,
      speed: 0.40 + hash01(s + 5.0) * 0.55,
      scale: 0.026 + hash01(s + 6.0) * 0.030,
    })
  }
  let mote_mat = @core.MeshBasicMaterial::new()
  mote_mat.color = Some(@m3.Color::from_hex(0xffe484))
  mote_mat.transparent = true
  mote_mat.opacity = 0.82
  mote_mat.blending = @core.AdditiveBlending
  mote_mat.depth_write = false
  let motes_mesh = @core.InstancedMesh::new(
    geometry=@geometries.OctahedronGeometry::new(radius=1.0, detail=0),
    material=Single(mote_mat),
    mote_data.length(),
  )
  motes_mesh.frustum_culled = false
  root.add(motes_mesh) |> ignore

  { root, motes_mesh, mote_data, pose: @core.Object3D::new(), }
}

///|
fn GhibliScenery::update(self : GhibliScenery, time : Double) -> Unit {
  for i, m in self.mote_data {
    let t = time * m.speed + m.phase
    let pulse = 0.60 + 0.40 * @math.sin(t * 2.3)
    self.pose.position.set(
      m.origin.x + @math.cos(t) * m.radius,
      m.origin.y + @math.sin(t * 0.7) * 0.36,
      m.origin.z + @math.sin(t * 0.9) * m.radius,
    )
    |> ignore
    let s = m.scale * pulse
    self.pose.scale.set(s, s, s) |> ignore
    self.pose.update_matrix()
    self.motes_mesh.set_matrix_at(i, self.pose.matrix) |> ignore
  }
  if self.motes_mesh.kind is Mesh(mesh) && mesh.kind is InstancedMesh(data) {
    data.instance_matrix.set_needs_update(true)
  }
}
