///|
/// Progressive GPU texture pre-warming queue sorted nearest-first from spawn.
priv struct WarmQueue {
  textures : Array[@core.Texture]
  mut cursor : Int32
}

///|
fn WarmQueue::new(scene : @core.Object3D, origin : @m3.Vector3) -> WarmQueue {
  let seen : Map[String, (Double, @core.Texture)] = Map([])
  let center = @m3.Vector3::new(0, 0, 0)
  fn record(tex : @core.Texture?, dist_sq : Double) {
    if tex is Some(t) {
      match seen.get(t.uuid) {
        Some((prev, _)) => if dist_sq < prev { seen[t.uuid] = (dist_sq, t) }
        None => seen[t.uuid] = (dist_sq, t)
      }
    }
  }
  scene.traverse(fn(node) {
    guard node.kind is Mesh(mesh) else { return }
    center.set_from_matrix_position(node.matrix_world) |> ignore
    let dist_sq = center.distance_to_squared(origin)
    for material in mesh_materials(mesh.material) {
      record(material.map, dist_sq)
      record(material.normal_map, dist_sq)
      record(material.roughness_map, dist_sq)
      record(material.metalness_map, dist_sq)
      record(material.emissive_map, dist_sq)
      record(material.ao_map, dist_sq)
      record(material.bump_map, dist_sq)
      record(material.alpha_map, dist_sq)
    }
  })
  let ordered = seen.values().to_array()
  ordered.sort_by(fn(a, b) { a.0.compare(b.0) })
  { textures: ordered.map(fn(entry) { entry.1 }), cursor: 0, }
}

///|
/// Pre-warms shader first-use bindings, GPU buffers, VAOs, and textures across
/// all 360 degrees around the starting position using a 1x1 viewport/scissor pass
/// so rapid camera rotation immediately after entering the game does not trigger
/// cold WebGL upload storms.
fn View::warm_surroundings(self : View) -> Unit {
  let camera = self.third
  let perspective = camera.as_perspective_camera()
  let saved_pos = camera.position.clone()
  let saved_quat = camera.quaternion.clone()
  let saved_fov = perspective.fov
  let saved_shadows = self.lighting.set_shadow_auto_update(false)
  let saved_cutaway = self.cutaway.enabled.value
  let eye = self.root.position.clone().add(@m3.Vector3::new(0, 3.8, 0))
  self.cutaway.player.copy(self.root.position) |> ignore
  self.cutaway.enabled.set(0)
  // Temporarily mount projectile meshes in front of the warm-up camera so
  // first player/enemy shots never trigger synchronous shader compilation or
  // buffer uploads during gameplay.
  let projectile_warm = @core.Group::new()
  let p_pos = eye.clone().add(@m3.Vector3::new(0, 0, -4))
  for
    (geom, mat) in [
      (self.projectiles.shell, self.projectiles.friendly),
      (self.projectiles.geometry, self.projectiles.bright),
      (self.projectiles.geometry, self.projectiles.hostile),
    ] {
    let m = @core.Mesh::new(geometry=geom, material=Single(mat))
    m.position.copy(p_pos) |> ignore
    m.frustum_culled = false
    projectile_warm.add(m) |> ignore
  }
  self.scene.add(projectile_warm) |> ignore
  projectile_warm.update_matrix_world(force=true)

  // Render 4 wide-FOV cardinal headings from the center eye AND 4 cardinal
  // third-person orbit positions into a 1x1 pixel viewport/scissor on the
  // screen framebuffer (exact sRGB + tone-mapped program pipeline, ~0 fill cost).
  // Warming both the center and orbit poses ensures adjacent portal rooms that
  // become visible when the camera boom swings around corners are already GPU-resident.
  self.renderer.set_viewport(0, 0, 1, 1)
  self.renderer.set_scissor(0, 0, 1, 1)
  self.renderer.set_scissor_test(true)
  perspective.fov = 105
  camera.update_projection_matrix()
  let pitch = 0.14
  for pass in 0..<8 {
    let heading = self.yaw + (pass % 4).to_double() * (@math.PI / 2)
    let fx = @math.sin(heading) * @math.cos(pitch)
    let fy = -@math.sin(pitch)
    let fz = @math.cos(heading) * @math.cos(pitch)
    if pass < 4 {
      camera.position.copy(eye) |> ignore
    } else {
      let orbit_dist = Double::min(self.distance, 12.0)
      camera.position.set(
        eye.x - fx * orbit_dist,
        eye.y + Double::max(1.5, -fy * orbit_dist),
        eye.z - fz * orbit_dist,
      )
      |> ignore
    }
    let look = @m3.Vector3::new(
      camera.position.x + fx * 10,
      camera.position.y + fy * 10,
      camera.position.z + fz * 10,
    )
    camera.look_at(look)
    camera.update_matrix_world(force=true)
    self.lighting.set_shadow_auto_update(pass == 0) |> ignore
    self.renderer.render(self.scene, camera)
    self.room_visibility.restore()
  }

  self.scene.remove(projectile_warm) |> ignore
  self.renderer.set_scissor_test(false)
  self.renderer.set_viewport(
    0,
    0,
    @host.width().to_double(),
    @host.height().to_double(),
  )
  self.lighting.set_shadow_auto_update(saved_shadows) |> ignore
  self.cutaway.enabled.set(saved_cutaway)
  perspective.fov = saved_fov
  camera.update_projection_matrix()
  camera.position.copy(saved_pos) |> ignore
  camera.quaternion.copy(saved_quat) |> ignore
  camera.update_matrix_world(force=true)
}

///|
/// Incrementally uploads remaining distant city textures across idle/gameplay
/// frames so entering new districts later also avoids texture upload spikes.
pub fn View::warm_step(self : View, max_textures : Int32) -> Unit {
  if !self.renderer.initialized() {
    return
  }
  let queue = self.warm
  let total = queue.textures.length()
  if queue.cursor >= total || max_textures <= 0 {
    return
  }
  let mut uploaded = 0
  while queue.cursor < total && uploaded < max_textures {
    let texture = queue.textures[queue.cursor]
    queue.cursor += 1
    self.renderer.init_texture(texture)
    uploaded += 1
  }
}
