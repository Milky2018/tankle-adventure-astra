///|
/// Packed meshes can reference the same initial index texture. Each batch
/// rewrites those indices for its own camera-visible draws.
fn separate_batch_draw_list(
  node : @core.Object3D,
  sources : Set[String],
) -> Unit {
  guard node.kind is Mesh({ kind: BatchedMesh(batch), .. }) &&
    batch._indirect_texture is Some(texture) &&
    texture.image() is DataImage({ data: Some(ids), width, height, .. }) else {
    return
  }
  if sources.contains(texture.source.uuid) {
    let owned = @core.DataTexture::new(
      data=ids.clone(),
      width~,
      height~,
      format=texture.format,
      type_=texture.type_,
    )
    owned.set_needs_update(true)
    batch._indirect_texture = Some(owned)
  } else {
    sources.insert(texture.source.uuid)
  }
}

///|
/// The packed city never changes the placements inside a scenery batch.
/// Cache their bounds once and reuse the draw list storage for each camera.
fn install_static_batch(
  node : @core.Object3D,
  pass : Ref[OcclusionBuffer?],
  cut : Cutaway,
) -> Unit {
  guard (node.name.has_prefix("static/") || node.name == "Workshop fittings") &&
    node.kind
    is Mesh(
      { kind: BatchedMesh(batch), material: Single(material), geometry, .. },
    ) &&
    node.extension is None &&
    !material.transparent &&
    material.depth_test &&
    material.depth_write &&
    material.wireframe != Some(true) &&
    geometry.index is Some(index) &&
    batch._indirect_texture is Some(texture) &&
    texture.source.data is DataImage({ data: Some(ids), .. }) else {
    return
  }
  let matrix = @m3.Matrix4::new()
  let bytes = index.array().bytes_per_element()
  let original = node.matrix_world.clone()
  let distance = if scene_field(material.user_data, "renderRole")
    is Some("enclosure" | "backdrop" | "structure") {
    cut.exterior_distance
  } else {
    cut.distance
  }
  // Static batches maintain their own occlusion- and distance-culled draw lists.
  batch.per_object_frustum_culled = false
  batch.sort_objects = false
  batch._visibility_changed = false
  let draws = []
  let blocks : Map[(Int32, Int32, Int32), @m3.Box3] = Map([])
  let center = @m3.Vector3::new(0, 0, 0)
  for i, instance in batch._instance_info {
    if instance.active && instance.visible {
      let geom = batch._geometry_info[instance.geometry_index]
      node.get_matrix_at(i, matrix) |> ignore
      let bounds = node
        .get_bounding_sphere_at(instance.geometry_index, @m3.Sphere::new())
        .unwrap()
        .apply_matrix4(matrix)
      let box = node
        .get_bounding_box_at(instance.geometry_index, @m3.Box3::new())
        .unwrap()
        .apply_matrix4(matrix)
        .apply_matrix4(original)
      box.get_center(center) |> ignore
      let cell = (
        (center.x / 32).floor().to_int(),
        (center.y / 24).floor().to_int(),
        (center.z / 32).floor().to_int(),
      )
      blocks.get_or_init(cell, () => @m3.Box3::new()).union(box) |> ignore
      draws.push(
        (
          i,
          bounds,
          box,
          (geom.start * bytes).to_double(),
          geom.count.to_double(),
        ),
      )
    }
  }
  // Group identical geometry ranges together so WebGPU merged draws collapse
  // repeated instances into single instanced drawIndexed calls.
  draws.sort_by(fn(a, b) {
    let cmp_start = a.3.compare(b.3)
    if cmp_start != 0 {
      return cmp_start
    }
    let cmp_count = a.4.compare(b.4)
    if cmp_count != 0 {
      return cmp_count
    }
    a.0.compare(b.0)
  })
  let frustum = @m3.Frustum::new()
  let merged_starts = batch._merged_draw_starts
  let merged_counts = batch._merged_draw_counts
  let merged_instances = batch._merged_draw_instance_counts
  fn prepare(camera : @core.Object3D, color : Bool) {
    matrix
    .multiply_matrices(
      camera.projection_matrix(),
      camera.matrix_world_inverse(),
    )
    .multiply(node.matrix_world)
    |> ignore
    frustum.set_from_projection_matrix(
      matrix,
      coordinate_system=camera.as_camera().coordinate_system,
      reversed_depth=camera.reversed_depth(),
    )
    |> ignore
    let mut n = 0
    let mut merged = 0
    let mut changed = false
    let stable = color && node.matrix_world.equals(original)
    let range = distance.value
    for entry in draws {
      let (id, bounds, box, start, count) = entry
      if frustum.intersects_sphere(bounds) {
        if stable &&
          (
            box.distance_to_point(cut.player) > range + 0.03 ||
            (pass.val is Some(depth) && depth.hidden(box))
          ) {
          continue
        }
        // The reflected view and the shadow map can leave a different list.
        if ids.get_int(n) != id ||
          batch._multi_draw_counts.get(n) != count ||
          batch._multi_draw_starts.get(n) != start {
          ids[n] = id.to_double()
          batch._multi_draw_starts[n] = start
          batch._multi_draw_counts[n] = count
          changed = true
        }
        if merged > 0 &&
          merged_starts.get(merged - 1) == start &&
          merged_counts.get(merged - 1) == count {
          merged_instances[merged - 1] = merged_instances.get(merged - 1) + 1.0
        } else {
          merged_starts[merged] = start
          merged_counts[merged] = count
          merged_instances[merged] = 1.0
          merged += 1
        }
        n += 1
      }
    }
    batch._multi_draw_count = n
    batch._merged_draw_count = merged
    batch._multi_draw_bytes_per_element = bytes
    if changed {
      texture.set_needs_update(true)
    }
  }
  node.set_extension(BatchFootprint::{
    placement: original,
    blocks: blocks.values().to_array(),
    last: 0,
  })
  |> ignore
  node.on_before_render = (_, scene, camera, _, _, _) => {
    prepare(camera, scene.as_scene().override_material is None)
  }
  node.on_before_shadow = (_, _, _, camera, _, _, _) => prepare(camera, false)
}

///|
/// A single sphere around an entire district can intersect a mirror or shadow
/// frustum even when every occupied block lies outside it.
priv struct BatchFootprint {
  placement : @m3.Matrix4
  blocks : Array[@m3.Box3]
  mut last : Int32
}

///|
impl @core.Object3DExtension for BatchFootprint with fn type_name(_) {
  "BatchedMesh"
}

///|
impl @core.Object3DExtension for BatchFootprint with fn construct(_) {
  @core.BatchedMesh::new(0, 0)
}

///|
impl @core.Object3DExtension for BatchFootprint with fn intersects_frustum(
  self,
  node,
  frustum,
) {
  guard frustum is Single(f) && node.matrix_world.equals(self.placement) else {
    return node.intersects_frustum_kind(frustum)
  }
  if self.blocks.is_empty() {
    return false
  }
  if f.intersects_box(self.blocks[self.last]) {
    return true
  }
  for i, box in self.blocks {
    if f.intersects_box(box) {
      self.last = i
      return true
    }
  }
  false
}
