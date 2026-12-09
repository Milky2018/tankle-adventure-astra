///|
/// Project the impact hall's roof monitor onto the concrete, machinery and
/// moving vehicles. The two rows of glazing share four-metre mullion bays.
fn apply_proving_daylight(
  world_pos : @tsl.Node,
  inner_model : @tsl.LightingModel,
  reflected_light : @tsl.ReflectedLight,
  builder : @tsl.NodeBuilder,
) -> Unit {
  let proving_edge = @tsl.min(
    world_pos.sub(@tsl.vec3_of([106.0, 15.2, -198.0])),
    @tsl.vec3_of([172.0, 36.0, -128.5]).sub(world_pos),
  ).to_var()
  @tsl.if_(@tsl.all(proving_edge.greater_than(@tsl.vec3(0.0))), fn() {
    let fade = @tsl.smoothstep(
        0.0,
        2.0,
        @tsl.min(proving_edge.x(), proving_edge.z()),
      )
      .mul(@tsl.smoothstep(0.0, 0.65, proving_edge.y()))
      .to_var()
    let ray = @tsl.vec3_of([1.0, 0.49, -0.48])
    let run = @tsl.max(0.0, @tsl.float(171.52).sub(world_pos.x())).to_var()
    let pane = world_pos.zy().add(ray.zy().mul(run)).to_var()
    let edges = @tsl.min(
      pane.sub(@tsl.vec2_of([-193.0, 28.2])),
      @tsl.vec2_of([-141.8, 34.46]).sub(pane),
    )
    let rim = @tsl.min(edges.x(), edges.y()).to_var()
    let penumbra = run.mul(0.014).add(0.08).to_var()
    let window = @tsl.smoothstep(penumbra.negate(), penumbra, rim).to_var()
    let jamb = @tsl.abs(
        @tsl.fract(pane.x().add(193.0).mul(0.25).add(0.5)).sub(0.5),
      )
      .mul(4.0)
      .sub(0.12)
    let sash = @tsl.min(jamb, @tsl.abs(pane.y().sub(31.30)).sub(0.11))
    let frame = @tsl.mix(
      0.22,
      1.0,
      @tsl.smoothstep(penumbra.negate(), penumbra, sash),
    )
    reflected_light.indirect_diffuse.add_assign(
      @tsl.diffuse_color
      .rgb()
      .mul(@tsl.vec3_of([0.18, 0.21, 0.24]))
      .mul(@tsl.smoothstep(-9.0, 3.0, rim))
      .mul(fade),
    )
    @tsl.if_(window.greater_than(0.0), fn() {
      let dir = @tsl.normalize(
        @tsl.camera_view_matrix.mul(@tsl.vec4_of([ray, 0.0])).xyz(),
      )
      let color = @tsl.vec3_of([8.8, 8.1, 6.9]).mul(window).mul(frame).mul(fade)
      let original_spec = reflected_light.direct_specular.to_var()
      let light_data = @tsl.LightData::direct(dir, color)
      light_data.reflected_light = Some(reflected_light)
      inner_model.direct(@core.JsValue::of(light_data), builder)
      reflected_light.direct_specular.assign(
        @tsl.mix(original_spec, reflected_light.direct_specular, 0.24),
      )
    })
    |> ignore
  })
  |> ignore
}
