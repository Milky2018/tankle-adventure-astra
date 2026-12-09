///|
/// Beam segments share one draw. Dust and light each use a billboard batch
/// because their blend modes differ. Extra pages are reused after busy fights.
priv struct EffectBatch {
  scene : @core.Object3D
  geometry : @core.BufferGeometry
  material : @core.Material
  pages : Array[@core.Object3D]
  pose : @core.Object3D
  tint : @m3.Color
  mut used : Int32
}

///|
const EffectPageSize = 128

///|
fn EffectBatch::new(
  scene : @core.Object3D,
  geometry : @core.BufferGeometry,
  material : @core.Material,
) -> EffectBatch {
  {
    scene,
    geometry,
    material,
    pages: [],
    pose: @core.Object3D::new(),
    tint: @m3.Color::from_hex(0xffffff),
    used: 0,
  }
}

///|
fn EffectBatch::put(self : EffectBatch, hue : Int32) -> Unit {
  let page = self.used / EffectPageSize
  let index = self.used % EffectPageSize
  if page == self.pages.length() {
    let mesh = @core.InstancedMesh::new(
      geometry=self.geometry,
      material=Single(self.material),
      EffectPageSize,
    )
    mesh.frustum_culled = false
    self.scene.add(mesh) |> ignore
    self.pages.push(mesh)
  }
  self.pose.update_matrix()
  self.pages[page]
  .set_matrix_at(index, self.pose.matrix)
  .set_color_at(index, self.tint.set_hex(hue))
  |> ignore
  self.used += 1
}

///|
fn EffectBatch::finish(self : EffectBatch) -> Unit {
  for i, page in self.pages {
    let count = Int32::max(
      0,
      Int32::min(EffectPageSize, self.used - i * EffectPageSize),
    )
    page.visible = count > 0
    if page.kind is Mesh(mesh) && mesh.kind is InstancedMesh(data) {
      mesh.count = count
      if count > 0 {
        data.instance_matrix.set_needs_update(true)
        if data.instance_color is Some(c) {
          c.set_needs_update(true)
        }
      }
    }
  }
  self.used = 0
}

///|
fn EffectBatch::stroke(
  self : EffectBatch,
  from : @sim.Vec3,
  to : @sim.Vec3,
  width : Double,
  hue : Int32,
) -> Unit {
  self.pose.position.copy(vector(from.lerp(to, 0.5))) |> ignore
  self.pose.scale.set(width, width, from.distance(to)) |> ignore
  self.pose.look_at(vector(to))
  self.put(hue)
}

///|
fn EffectBatch::puff(
  self : EffectBatch,
  p : @sim.Vec3,
  width : Double,
  height : Double,
  opacity : Double,
  hue : Int32,
) -> Unit {
  self.pose.position.set(p.x, p.y, p.z) |> ignore
  self.pose.scale.set(width, height, opacity) |> ignore
  self.put(hue)
}

///|
fn puff_material(dust~ : Bool) -> @core.Material {
  let mat = @tsl.NodeMaterial::new()
  mat.transparent = true
  mat.depth_write = false
  if !dust {
    mat.blending = @core.AdditiveBlending
  }
  let inst = @tsl.reference_attribute("instanceMatrix", type_="mat4")
  let inst_color = @tsl.reference_attribute("instanceColor", type_="vec3")
  let vertex_node = @tsl.fn_(fn(_, _) {
    let center = @tsl.model_view_matrix.mul(inst[3]).to_var()
    let offset = @tsl.position_geometry
      .xy()
      .mul(@tsl.vec2_of([inst[0].x(), inst[1].y()]))
    let placed = @tsl.vec4_of([center.xy().add(offset), center.z(), center.w()])
    Some(@tsl.camera_projection_matrix.mul(placed))
  }).call([])
  let coord = @tsl.uv().mul(2.0).sub(1.0).to_varying(name="puffCoord")
  let tint = inst_color.to_varying(name="puffTint")
  let strength = inst[2].z().to_varying(name="puffStrength")
  let fragment_node = @tsl.fn_(fn(_, _) {
    let (light, alpha) = if dust {
      let edge = @tsl.length(coord).add(
        @tsl.sin(coord.x().mul(11.0).add(coord.y().mul(4.0)))
        .mul(@tsl.sin(coord.y().mul(9.0)))
        .mul(0.10),
      )
      let alpha = @tsl.smoothstep(0.24, 1.0, edge).one_minus().mul(0.63)
      let light = tint.mul(coord.y().mul(0.23).add(0.87))
      (light, alpha)
    } else {
      let r = @tsl.length(coord)
      let spoke = @tsl.min(
        @tsl.abs(coord.x()),
        @tsl.min(
          @tsl.abs(@tsl.dot(coord, @tsl.vec2_of([0.5, 0.866]))),
          @tsl.abs(@tsl.dot(coord, @tsl.vec2_of([0.5, -0.866]))),
        ),
      )
      let blades = @tsl.exp(spoke.mul(-22.0)).mul(@tsl.exp(r.mul(-2.8)))
      let alpha = @tsl.exp(r.mul(-4.8))
        .mul(1.4)
        .add(blades)
        .mul(@tsl.smoothstep(0.68, 1.0, r).one_minus())
      let light = @tsl.mix(
        tint,
        @tsl.vec3_of([1.0, 0.94, 0.75]),
        @tsl.exp(r.mul(-14.0)),
      )
      (light, alpha)
    }
    Some(
      @tsl.vec4_of([light, @tsl.clamp(alpha.mul(strength), low=0.0, high=1.0)]),
    )
  }).call([])
  let nm = @tsl.NodeMaterial::of(mat).unwrap()
  nm.vertex_node = Some(vertex_node)
  nm.fragment_node = Some(fragment_node)
  mat
}
