///|
/// The open roof takes over gradually on the last stretch of the signal ramp.
/// Lower floors occupy the same plan coordinates.
fn signal_exposure(p : @sim.Vec3) -> Double {
  smooth(29, 39.5, p.y) *
  smooth(150, 156, p.x) *
  (1 - smooth(216, 224, p.x)) *
  smooth(108, 138, p.z) *
  (1 - smooth(154, 163, p.z))
}

///|
/// Both the billboard sun and the live shadow camera use this bearing.
const SignalSunBearing : Double = -0.98

///|
fn basin_light(ray : @tsl.Node, basin : @core.Texture) -> @tsl.Node {
  let u = @tsl.atan(ray.x(), x=ray.z())
    .sub(SignalSunBearing)
    .div(6.2831853)
    .add(0.197)
  let v = @tsl.clamp(
    @tsl.asin(@tsl.clamp(ray.y(), low=-1.0, high=1.0))
    .sub(0.105)
    .mul(0.85)
    .add(0.50),
    low=0.004,
    high=0.996,
  )
  let uv = @tsl.vec2_of([u, v]).to_var()
  let dx = @tsl.d_fdx(uv).to_var()
  let dy = @tsl.d_fdy(uv).to_var()
  let dx_fixed = @tsl.vec2_of([dx.x().sub(@tsl.floor(dx.x().add(0.5))), dx.y()])
  let dy_fixed = @tsl.vec2_of([dy.x().sub(@tsl.floor(dy.x().add(0.5))), dy.y()])
  @tsl.texture(basin, uv_node=uv)
  .set_update_matrix(false)
  .grad(dx_fixed, dy_fixed)
  .rgb()
}

///|
fn signal_sky(
  sky : @core.Object3D?,
  exposure : FloatUniform,
  panorama : @core.Texture,
) -> Unit {
  guard sky is Some(node) &&
    node.get_material() is Some(Single(material)) &&
    @tsl.NodeMaterial::of(material) is Some(nm) else {
    return
  }
  let basin_ray = @tsl.position_geometry.to_varying(name="basinRay")
  let exposure_node = exposure.node
  nm.color_node = Some(
    @tsl.fn_(fn(_, _) {
      let base = @tsl.material_color.to_var()
      @tsl.if_(exposure_node.greater_than(0.0), fn() {
        let light = basin_light(@tsl.normalize(basin_ray), panorama)
        base.assign(
          @tsl.vec4_of([@tsl.mix(base.rgb(), light, exposure_node), base.a()]),
        )
      })
      |> ignore
      Some(base)
    }).call([]),
  )
  material.custom_program_cache_key = Some(() => "signal-basin-sky")
}

///|
fn apply_signal_air(
  color : @tsl.Node,
  world_pos : @tsl.Node,
  exposure : @tsl.Node,
  basin : @core.Texture,
) -> Unit {
  @tsl.if_(exposure.greater_than(0.001), fn() {
    let ray = world_pos.sub(@tsl.camera_position).to_var()
    let veil = @tsl.smoothstep(48.0, 198.0, @tsl.length(ray)).mul(exposure)
    let sky_light = basin_light(@tsl.normalize(ray), basin)
    color.assign(@tsl.mix(color, sky_light, veil))
  })
  |> ignore
}

///|
/// The low sun catches settled water in the slab joints and shallow hollows.
/// The roughness map leaves the surrounding aggregate matte.
fn apply_roof_paving_glaze(
  outgoing : @tsl.Node,
  world_pos : @tsl.Node,
  exposure : @tsl.Node,
  basin : @core.Texture,
) -> Unit {
  let to_eye = @tsl.normalize(@tsl.camera_position.sub(world_pos)).to_var()
  let roof_normal = @tsl.normal_world.to_var()
  let film = @tsl.smoothstep(0.32, 0.72, @tsl.roughness)
    .one_minus()
    .mul(exposure)
  let fresnel = @tsl.pow(
    @tsl.clamp(@tsl.dot(roof_normal, to_eye), low=0.0, high=1.0).one_minus(),
    1.8,
  )
  let glaze = basin_light(@tsl.reflect(to_eye.negate(), roof_normal), basin)
  outgoing.assign(@tsl.mix(outgoing, glaze, film.mul(fresnel).mul(0.39)))
}
