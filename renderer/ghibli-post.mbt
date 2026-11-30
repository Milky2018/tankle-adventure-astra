///|
/// Offscreen render target + fullscreen post-processing pass that adds
/// Studio Ghibli warm sepia hand-drawn ink outlines (depth + reconstructed
/// view-space normal creases + chroma edges), pigment vibrancy, and paper grain.
priv struct GhibliPost {
  target : @core.RenderTarget
  scene : @core.Object3D
  camera : @core.Object3D
  resolution : @m3.Vector2
  proj_inv : @m3.Matrix4
  near_u : @core.Uniform
  far_u : @core.Uniform
  shading_u : @core.Uniform
  ink_u : @core.Uniform
  vibrancy_u : @core.Uniform
  paper_u : @core.Uniform
  time_u : @core.Uniform
  mut width : Int32
  mut height : Int32
}

///|
fn GhibliPost::new() -> GhibliPost {
  let w = Int32::max(
    1,
    (@host.width().to_double() * @host.pixel_ratio()).to_int(),
  )
  let h = Int32::max(
    1,
    (@host.height().to_double() * @host.pixel_ratio()).to_int(),
  )
  let depth_tex = @core.DepthTexture::new(
    width=w,
    height=h,
    min_filter=@core.NearestFilter,
    mag_filter=@core.NearestFilter,
  )
  let target = @core.RenderTarget::new(
    width=w,
    height=h,
    depth_texture=depth_tex,
    type_=@core.HalfFloatType,
    min_filter=@core.LinearFilter,
    mag_filter=@core.LinearFilter,
  )
  let resolution = @m3.Vector2::new(w.to_double(), h.to_double())
  let proj_inv = @m3.Matrix4::new()
  let near_u = @core.Uniform::new(Number(0.15))
  let far_u = @core.Uniform::new(Number(530.0))
  let shading_u = @core.Uniform::new(Number(1.0))
  let ink_u = @core.Uniform::new(Number(1.0))
  let vibrancy_u = @core.Uniform::new(Number(1.05))
  let paper_u = @core.Uniform::new(Number(1.0))
  let time_u = @core.Uniform::new(Number(0.0))

  let mat = @core.ShaderMaterial::new()
  mat.depth_test = false
  mat.depth_write = false
  mat.uniforms = Some(
    Map([
      ("tColor", @core.Uniform::new(Texture(target.texture()))),
      ("tDepth", @core.Uniform::new(Texture(depth_tex))),
      ("uResolution", @core.Uniform::new(Vector2(resolution))),
      ("uProjInv", @core.Uniform::new(Matrix4(proj_inv))),
      ("uNear", near_u),
      ("uFar", far_u),
      ("uShading", shading_u),
      ("uInk", ink_u),
      ("uVibrancy", vibrancy_u),
      ("uPaper", paper_u),
      ("uTime", time_u),
    ]),
  )

  mat.vertex_shader = Some(
    (
      #|varying vec2 vUv;
      #|void main() {
      #|  vUv = uv;
      #|  gl_Position = vec4(position.xy, 0.0, 1.0);
      #|}
    ),
  )
  mat.fragment_shader = Some(
    (
      #|#include <common>
      #|#include <packing>
      #|uniform sampler2D tColor;
      #|uniform sampler2D tDepth;
      #|uniform vec2 uResolution;
      #|uniform mat4 uProjInv;
      #|uniform float uNear, uFar, uShading, uInk, uVibrancy, uPaper, uTime;
      #|varying vec2 vUv;
      #|
      #|float linearDepth(vec2 uv) {
      #|  float fragZ = texture2D(tDepth, clamp(uv, vec2(0.001), vec2(0.999))).x;
      #|  return viewZToOrthographicDepth(perspectiveDepthToViewZ(fragZ, uNear, uFar), uNear, uFar) * (uFar - uNear) + uNear;
      #|}
      #|
      #|vec3 viewPos(vec2 uv) {
      #|  float z = texture2D(tDepth, clamp(uv, vec2(0.001), vec2(0.999))).x * 2.0 - 1.0;
      #|  vec4 clip = vec4(uv * 2.0 - 1.0, z, 1.0);
      #|  vec4 vp = uProjInv * clip;
      #|  return vp.xyz / max(0.00001, vp.w);
      #|}
      #|
      #|vec3 reconstructNormal(vec2 uv, vec2 texel, vec3 pC) {
      #|  vec3 pL = viewPos(uv - vec2(texel.x, 0.0));
      #|  vec3 pR = viewPos(uv + vec2(texel.x, 0.0));
      #|  vec3 pD = viewPos(uv - vec2(0.0, texel.y));
      #|  vec3 pU = viewPos(uv + vec2(0.0, texel.y));
      #|  vec3 dx = abs(pR.z - pC.z) < abs(pC.z - pL.z) ? (pR - pC) : (pC - pL);
      #|  vec3 dy = abs(pU.z - pC.z) < abs(pU.z - pD.z) ? (pU - pC) : (pC - pD);
      #|  return normalize(cross(dx, dy));
      #|}
      #|
      #|float paperHash(vec2 p) {
      #|  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
      #|}
      #|
      #|void main() {
      #|  vec2 texel = 1.0 / uResolution;
      #|  vec2 pix = vUv * uResolution;
      #|  float grain = paperHash(floor(pix * 0.5)) * 0.5 + paperHash(floor(pix * 0.23 + 7.1)) * 0.5;
      #|  vec3 base = texture2D(tColor, vUv).rgb;
      #|
      #|  float dC = linearDepth(vUv);
      #|  float skyMask = step(uFar * 0.92, dC);
      #|
      #|  // Distance-scaled outline kernel: bold in foreground, delicate in far background
      #|  float radius = mix(1.25, 0.72, smoothstep(8.0, 95.0, dC)) * clamp(0.65 + 0.35 * uInk, 0.5, 1.6);
      #|  vec2 stepUv = texel * radius;
      #|
      #|  float dL = linearDepth(vUv - vec2(stepUv.x, 0.0));
      #|  float dR = linearDepth(vUv + vec2(stepUv.x, 0.0));
      #|  float dD = linearDepth(vUv - vec2(0.0, stepUv.y));
      #|  float dU = linearDepth(vUv + vec2(0.0, stepUv.y));
      #|  float dDL = linearDepth(vUv + vec2(-stepUv.x, -stepUv.y) * 0.8);
      #|  float dUR = linearDepth(vUv + vec2(stepUv.x, stepUv.y) * 0.8);
      #|
      #|  vec3 pC = viewPos(vUv);
      #|  vec3 nC = reconstructNormal(vUv, texel, pC);
      #|  vec3 viewDir = normalize(-pC);
      #|  float grazing = 1.0 - abs(dot(nC, viewDir));
      #|
      #|  // 1. Silhouette depth edge (grazing-angle compensated to prevent flat floor artifacts)
      #|  float lapDepth = abs(dL + dR - 2.0 * dC) + abs(dU + dD - 2.0 * dC) +
      #|                   0.5 * abs(dDL + dUR - 2.0 * dC);
      #|  float depthThresh = dC * (0.045 + 0.22 * pow(grazing, 3.0));
      #|  float depthEdge = smoothstep(depthThresh, depthThresh * 2.1, lapDepth);
      #|
      #|  // 2. Architectural & mechanical crease edge from reconstructed view-space normals
      #|  float normalEdge = 0.0;
      #|  if (skyMask < 0.5 && dC < 125.0 && uInk > 0.005) {
      #|    vec3 nR = reconstructNormal(vUv + vec2(stepUv.x, 0.0), texel, viewPos(vUv + vec2(stepUv.x, 0.0)));
      #|    vec3 nU = reconstructNormal(vUv + vec2(0.0, stepUv.y), texel, viewPos(vUv + vec2(0.0, stepUv.y)));
      #|    float nDiff = (1.0 - clamp(dot(nC, nR), -1.0, 1.0)) + (1.0 - clamp(dot(nC, nU), -1.0, 1.0));
      #|    float sameSurf = 1.0 - smoothstep(dC * 0.03, dC * 0.09, max(abs(dR - dC), abs(dU - dC)));
      #|    normalEdge = smoothstep(0.42, 0.92, nDiff) * sameSurf * (1.0 - smoothstep(32.0, 115.0, dC)) * 0.72;
      #|  }
      #|
      #|  // 3. Subtle pigment boundary line (catches brick trims & equipment markings)
      #|  vec3 cR = texture2D(tColor, vUv + vec2(texel.x, 0.0)).rgb;
      #|  vec3 cU = texture2D(tColor, vUv + vec2(0.0, texel.y)).rgb;
      #|  float colDiff = length(cR - base) + length(cU - base);
      #|  float colEdge = smoothstep(0.35, 0.85, colDiff) * (1.0 - smoothstep(10.0, 42.0, dC)) * (1.0 - skyMask) * 0.28;
      #|
      #|  float distFade = 1.0 - smoothstep(65.0, 195.0, dC);
      #|  float ink = clamp(max(depthEdge, max(normalEdge, colEdge)), 0.0, 1.0) * distFade * (0.86 + 0.22 * grain);
      #|  ink = clamp(ink * uInk, 0.0, 1.0);
      #|
      #|  // Warm Studio Ghibli sepia-umber ink mixed with darkened local pigment
      #|  vec3 sepiaInk = mix(vec3(0.048, 0.032, 0.026), base * 0.16, 0.38);
      #|  vec3 distInk = mix(sepiaInk, vec3(0.09, 0.16, 0.30), smoothstep(28.0, 110.0, dC) * 0.65 * uShading);
      #|  vec3 color = mix(base, distInk, ink * 0.88);
      #|
      #|  // Gouache pigment vibrancy + subtle warm watercolor paper tooth
      #|  float luma = dot(color, vec3(0.299, 0.587, 0.114));
      #|  color = max(vec3(0.0), mix(vec3(luma), color, uVibrancy));
      #|  color *= 1.0 + (grain - 0.5) * 0.034 * uPaper;
      #|
      #|  gl_FragColor = vec4(color, 1.0);
      #|  #include <tonemapping_fragment>
      #|  #include <colorspace_fragment>
      #|}
    ),
  )

  let quad = @core.Mesh::new(
    geometry=@geometries.PlaneGeometry::new(width=2.0, height=2.0),
    material=Single(mat),
  )
  quad.frustum_culled = false
  let post_scene = @core.Scene::new()
  post_scene.add(quad) |> ignore
  let post_cam = @core.OrthographicCamera::new(
    left=-1,
    right=1,
    top=1,
    bottom=-1,
    near=0,
    far=1,
  )
  {
    target,
    scene: post_scene,
    camera: post_cam,
    resolution,
    proj_inv,
    near_u,
    far_u,
    shading_u,
    ink_u,
    vibrancy_u,
    paper_u,
    time_u,
    width: w,
    height: h,
  }
}

///|
fn GhibliPost::resize(self : GhibliPost) -> Unit {
  let w = Int32::max(
    1,
    (@host.width().to_double() * @host.pixel_ratio()).to_int(),
  )
  let h = Int32::max(
    1,
    (@host.height().to_double() * @host.pixel_ratio()).to_int(),
  )
  if w != self.width || h != self.height {
    self.width = w
    self.height = h
    self.target.set_size(w, h)
    self.resolution.set(w.to_double(), h.to_double()) |> ignore
  }
}

///|
fn GhibliPost::render(
  self : GhibliPost,
  renderer : @webgl.WebGLRenderer,
  scene : @core.Object3D,
  camera : @core.Object3D,
  shading : Double,
  ink : Double,
  vibrancy : Double,
  paper : Double,
  time : Double,
) -> Unit {
  self.resize()
  let persp = camera.as_perspective_camera()
  self.near_u.value = Number(persp.near)
  self.far_u.value = Number(persp.far)
  self.shading_u.value = Number(shading)
  self.ink_u.value = Number(ink)
  self.vibrancy_u.value = Number(vibrancy)
  self.paper_u.value = Number(paper)
  self.time_u.value = Number(time)
  self.proj_inv.copy(camera.projection_matrix_inverse()) |> ignore

  renderer.set_render_target(Some(self.target))
  renderer.clear()
  renderer.render(scene, camera)
  renderer.set_render_target(None)
  renderer.render(self.scene, self.camera)
}
