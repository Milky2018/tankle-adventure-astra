///|
priv struct MirrorRefresh {
  mirror : @sim.Mirror
  face : @core.Object3D
  width : Double
  target : @core.RenderTarget
  texture_matrix : @m3.Matrix4
  virtual_camera : @core.Object3D
  half_height : Double
  mut seen : Bool
  mut age : Int32
  mut refresh : Bool
}

///|
/// Use the last visibility query to share secondary views. The pane under a
/// laser sight refreshes immediately, including a rotating carriage.
fn View::schedule_mirrors(
  self : View,
  camera : @core.Object3D,
  laser : Bool,
) -> Unit {
  let eye = point(camera.position)
  let ray = point(camera.get_world_direction(@m3.Vector3::new(0, 0, 0)))
  let mut focused : MirrorRefresh? = None
  let mut nearest = 1.0 / 0.0
  let mut next : MirrorRefresh? = None
  let mut priority = 0.0
  for m in self.mirrors {
    m.refresh = false
    if !m.seen {
      m.age = 0
      continue
    }
    m.seen = false
    m.age += 1
    let delta = m.mirror.position.sub(eye)
    let normal = m.mirror.normal()
    let angle = ray.dot(normal)
    if laser && angle.abs() > 0.0001 {
      let distance = delta.dot(normal) / angle
      let hit = ray.scale(distance).sub(delta)
      if distance > 0 &&
        distance < nearest &&
        hit.y.abs() <= m.half_height &&
        (hit.x * normal.z - hit.z * normal.x).abs() <= m.mirror.size / 2 {
        focused = Some(m)
        nearest = distance
      }
    }
    // Larger apparent panes warrant more frequent updates, while age keeps
    // small distant panes from starving. Cached images stay world-projected.
    let size = m.mirror.size / delta.length().max(1)
    let weight = @sim.clamp(size, 0.07, 1)
    let score = m.age.to_double() * weight
    if score > priority {
      next = Some(m)
      priority = score
    }
  }
  if focused is Some(m) {
    m.refresh = true
  }
  if next is Some(m) && (focused is None || m.age >= 8) {
    m.refresh = true
  }
}

///|
fn mirror_sign(x : Double) -> Double {
  if x > 0 {
    1.0
  } else if x < 0 {
    -1.0
  } else {
    0.0
  }
}

///|
/// Render scheduled mirror reflections before the main screen pass so WebGPU
/// never opens a nested render pass inside an active draw encoder.
fn View::refresh_mirrors(self : View, camera : @core.Object3D) -> Unit {
  let reflector_pos = @m3.Vector3::new(0, 0, 0)
  let camera_pos = @m3.Vector3::new(0, 0, 0)
  let rotation = @m3.Matrix4::new()
  let normal = @m3.Vector3::new(0, 0, 1)
  let view_vec = @m3.Vector3::new(0, 0, 0)
  let look_at_pos = @m3.Vector3::new(0, 0, -1)
  let target_vec = @m3.Vector3::new(0, 0, 0)
  let plane = @m3.Plane::new()
  let clip_plane = @m3.Vector4::new(0, 0, 0, 1)
  let q = @m3.Vector4::new(0, 0, 0, 1)
  let is_webgpu = self.renderer.coordinate_system() ==
    @core.WebGPUCoordinateSystem
  for m in self.mirrors {
    if !m.refresh {
      continue
    }
    m.age = 0
    let face = m.face
    let behind = point(camera.position)
      .sub(m.mirror.position)
      .dot(m.mirror.normal()) <
      0
    face.rotation.set(0, if behind { @math.PI } else { 0 }, 0) |> ignore
    face.update_matrix_world(force=true)
    reflector_pos.set_from_matrix_position(face.matrix_world) |> ignore
    camera_pos.set_from_matrix_position(camera.matrix_world) |> ignore
    rotation.extract_rotation(face.matrix_world) |> ignore
    normal.set(0, 0, 1).apply_matrix4(rotation) |> ignore
    view_vec.sub_vectors(reflector_pos, camera_pos) |> ignore
    if view_vec.dot(normal) > 0 {
      continue
    }
    view_vec.reflect(normal).negate().add(reflector_pos) |> ignore
    rotation.extract_rotation(camera.matrix_world) |> ignore
    look_at_pos.set(0, 0, -1).apply_matrix4(rotation).add(camera_pos) |> ignore
    target_vec
    .sub_vectors(reflector_pos, look_at_pos)
    .reflect(normal)
    .negate()
    .add(reflector_pos)
    |> ignore
    let virtual_camera = m.virtual_camera
    virtual_camera.as_camera().coordinate_system = self.renderer.coordinate_system()
    virtual_camera.position.copy(view_vec) |> ignore
    virtual_camera.up.set(0, 1, 0).apply_matrix4(rotation).reflect(normal)
    |> ignore
    virtual_camera.look_at(target_vec)
    match camera.as_camera().kind {
      PerspectiveCamera(src) => {
        let dst = virtual_camera.as_perspective_camera()
        dst.near = src.near
        dst.far = src.far
        dst.fov = src.fov
        dst.aspect = src.aspect
      }
      _ => ()
    }
    virtual_camera.update_matrix_world(force=true)
    let projection = virtual_camera.projection_matrix()
    projection.copy(camera.projection_matrix()) |> ignore
    let e = projection.elements
    e[8] *= -1.0
    e[12] *= -1.0
    // Project mirror-local coordinates into reflection UV space before cropping.
    m.texture_matrix
    .set(
      0.5, 0.0, 0.0, 0.5, 0.0, 0.5, 0.0, 0.5, 0.0, 0.0, 0.5, 0.5, 0.0, 0.0, 0.0,
      1.0,
    )
    .multiply(projection)
    .multiply(virtual_camera.matrix_world_inverse())
    .multiply(face.matrix_world)
    |> ignore
    // Oblique near-plane clipping (Terathon / Three.js ReflectorNode).
    plane.set_from_normal_and_coplanar_point(normal, reflector_pos) |> ignore
    plane.apply_matrix4(virtual_camera.matrix_world_inverse()) |> ignore
    clip_plane.set(
      plane.normal.x,
      plane.normal.y,
      plane.normal.z,
      plane.constant,
    )
    |> ignore
    q.x = (mirror_sign(clip_plane.x) + e[8]) / e[0]
    q.y = (mirror_sign(clip_plane.y) + e[9]) / e[5]
    q.z = -1.0
    q.w = (1.0 + e[10]) / e[14]
    let scale = (if is_webgpu { 1.0 } else { 2.0 }) / clip_plane.dot(q)
    clip_plane.multiply_scalar(scale) |> ignore
    e[2] = clip_plane.x
    e[6] = clip_plane.y
    e[10] = if is_webgpu { clip_plane.z } else { clip_plane.z + 1.0 }
    e[14] = clip_plane.w
    virtual_camera.projection_matrix_inverse().copy(projection).invert()
    |> ignore
    crop_to_glass(virtual_camera, m.texture_matrix, m.width, 3)

    // Render reflected view with room visibility tailored to the virtual eye.
    let saved_visible = face.visible
    face.visible = false
    let saved_target = self.renderer.get_render_target()
    let saved_auto_clear = self.renderer.auto_clear
    let saved_shadows = self.lighting.set_shadow_auto_update(false)
    let saved_aperture = self.cutaway.enabled.value
    self.cutaway.enabled.set(0)
    let saved_matrices = self.scene.matrix_world_auto_update
    self.scene.matrix_world_auto_update = false
    let hooks = self.scene.as_scene()
    let before = hooks.on_before_render
    hooks.on_before_render = fn(r, root, reflected, target) {
      before(r, root, reflected, target)
      self.room_visibility.apply(reflected, self.cutaway, reflected=true)
    }
    self.renderer.set_render_target(Some(m.target))
    self.renderer.auto_clear = true
    self.renderer.render(self.scene, virtual_camera)
    self.room_visibility.restore()
    hooks.on_before_render = before
    self.scene.matrix_world_auto_update = saved_matrices
    self.cutaway.enabled.set(saved_aperture)
    self.lighting.set_shadow_auto_update(saved_shadows) |> ignore
    self.renderer.auto_clear = saved_auto_clear
    self.renderer.set_render_target(saved_target)
    face.visible = saved_visible
  }
}

///|
/// Both sides of the glass can turn a beam. Keep its reflecting plane coincident
/// with the surface used by the raycaster, including on the indexed carriage.
fn View::install_mirrors(self : View, mirrors : Array[@sim.Mirror]) -> Unit {
  let pick_material = @tsl.MeshBasicNodeMaterial::new()
  pick_material.side = @core.DoubleSide
  pick_material.visible = false
  for mirror in mirrors {
    let key = "world/views/mirrors/\{mirror.id}/mesh"
    guard self.nodes.get(key) is Some(surface) && surface.kind is Mesh(mesh) else {
      continue
    }
    // The asset stretches the pane and its carrier together. The catalog width
    // is measured across the installed glass, before converting to local units.
    let width = mirror.size / surface.scale.x
    let glass = @geometries.PlaneGeometry::new(width~, height=3)
    let target = @core.RenderTarget::new(
      width=768,
      height=512,
      type_=@core.HalfFloatType,
      samples=0,
    )
    let texture_matrix = @m3.Matrix4::new()
    let tex_matrix_u = @tsl.uniform(texture_matrix)
    let v_uv = tex_matrix_u
      .mul(@tsl.vec4_of([@tsl.position_geometry, 1.0]))
      .to_varying(name="mirrorUv")
    let mirror_material = @tsl.MeshBasicNodeMaterial::new()
    mirror_material.side = @core.DoubleSide
    let nm = @tsl.NodeMaterial::of(mirror_material).unwrap()
    nm.color_node = Some(
      @tsl.fn_(fn(_, _) {
        let proj_uv = v_uv.xy().div(@tsl.max(v_uv.w(), 0.0001))
        let reflected = @tsl.texture(target.texture(), uv_node=proj_uv)
          .set_update_matrix(false)
          .rgb()
        Some(reflected.mul(@tsl.color(@m3.Color::from_hex(0xbcbcbc))))
      }).call([]),
    )
    mirror_material.custom_program_cache_key = Some(() => "tsl-planar-mirror")
    let face = @core.Mesh::new(geometry=glass, material=Single(mirror_material))
    face.name = surface.name
    // The authored node stays in the room visibility bins and holds the pick surface.
    face.layers = surface.layers
    mesh.geometry = glass
    mesh.material = Single(pick_material)
    surface.add(face) |> ignore
    // Test the glass against the opaque scene depth via native WebGPU/WebGL2
    // occlusion queries so mirrors behind walls skip reflection renders.
    face.render_order = 1
    @tsl.set_occlusion_test(face, true)
    let refresh : MirrorRefresh = {
      mirror,
      face,
      width,
      target,
      texture_matrix,
      virtual_camera: @core.PerspectiveCamera::new(
        fov=60,
        aspect=1,
        near=0.15,
        far=530,
      ),
      half_height: 1.5 *
      surface.get_world_scale(@m3.Vector3::new(0, 0, 0)).y.abs(),
      seen: false,
      age: 0,
      refresh: false,
    }
    self.mirrors.push(refresh)
    face.on_before_render = fn(_, _, camera, _, _, _) {
      if camera.id == self.camera().id &&
        self.renderer.get_render_target() is None &&
        self.renderer._current_render_context is Some({ camera: Some(_), .. }) {
        refresh.seen = !self.renderer.is_occluded(face)
      }
    }
  }
}

///|
/// Initialize the WebGPU backend (or WebGL2 fallback), precompile reflection
/// and screen pipelines, and pre-warm surrounding GPU resources.
pub fn View::prepare(self : View, ready : () -> Unit) -> Unit {
  self.lighting.update(point(self.root.position), self.scene)
  fn screen() {
    self.renderer.compile_async(self.scene, self.third, on_done=() => {
      self.warm_surroundings()
      ready()
    })
  }
  fn compile() {
    if self.mirrors.get(0) is Some(first) {
      let previous = self.renderer.get_render_target()
      self.renderer.set_render_target(Some(first.target))
      self.renderer.compile_async(self.scene, self.third, on_done=() => {
        self.renderer.set_render_target(previous)
        screen()
      })
    } else {
      screen()
    }
  }
  self.renderer.init(on_done=fn(error) {
    match error {
      None => compile()
      Some(msg) => abort("WebGPURenderer init failed: \{msg}")
    }
  })
}

///|
/// The reflector has set up its virtual eye and oblique near plane by the time
/// the scene starts drawing. Keep that plane, zoom onto the pane, and apply
/// the same UV remap to the glass so the reflected target stays on the ray.
fn crop_to_glass(
  camera : @core.Object3D,
  texture : @m3.Matrix4,
  width : Double,
  height : Double,
) -> Unit {
  let mut left = 1.0
  let mut bottom = 1.0
  let mut right = 0.0
  let mut top = 0.0
  for x in [-width / 2, width / 2] {
    for y in [-height / 2, height / 2] {
      let p = @m3.Vector4::new(x, y, 0, 1).apply_matrix4(texture)
      guard p.w > 0.0001 else { return }
      left = left.min(p.x / p.w)
      right = right.max(p.x / p.w)
      bottom = bottom.min(p.y / p.w)
      top = top.max(p.y / p.w)
    }
  }
  left = (left - 0.002).max(0)
  right = (right + 0.002).min(1)
  bottom = (bottom - 0.002).max(0)
  top = (top + 0.002).min(1)
  guard right > left && top > bottom else { return }
  let sx = 1.0 / (right - left)
  let sy = 1.0 / (top - bottom)
  let crop = @m3.Matrix4::new().make_scale(sx, sy, 1)
  crop.elements[12] = (1 - left - right) * sx
  crop.elements[13] = (1 - bottom - top) * sy
  let projection = camera.projection_matrix().premultiply(crop)
  camera.projection_matrix_inverse().copy(projection).invert() |> ignore
  crop.elements[12] = -left * sx
  crop.elements[13] = -bottom * sy
  texture.premultiply(crop) |> ignore
}
