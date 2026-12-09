///|
test "packed batches with a shared initial draw list can cull independently" {
  let floor = @core.BatchedMesh::new(2, 3)
  let wall = @core.BatchedMesh::new(2, 3)
  guard floor.kind is Mesh({ kind: BatchedMesh(a), .. }) &&
    wall.kind is Mesh({ kind: BatchedMesh(b), .. }) else {
    abort("expected two batched meshes")
  }
  b._indirect_texture = a._indirect_texture
  fn indices(batch : @core.BatchedMesh) -> @core.TypedArray {
    let texture = batch._indirect_texture.unwrap()
    guard texture.image() is DataImage({ data: Some(ids), .. }) else {
      abort("expected batch instance indices")
    }
    ids
  }
  indices(a)[0] = 1.0
  let sources = Set([])
  separate_batch_draw_list(floor, sources)
  separate_batch_draw_list(wall, sources)
  assert_eq(indices(b).get_int(0), 1)
  indices(b)[0] = 0.0
  assert_eq(indices(a).get_int(0), 1)
}
