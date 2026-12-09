///|
fn freight_min() -> @tsl.Node {
  @tsl.vec3_of([-146.4, 7.5, -12.0])
}

///|
fn freight_max() -> @tsl.Node {
  @tsl.vec3_of([-64.0, 21.5, 42.0])
}

///|
fn freight_sun() -> @tsl.Node {
  @tsl.vec3_of([-1.0, 0.32, 0.42])
}

///|
fn freight_sill() -> @tsl.Node {
  @tsl.vec2_of([-10.0, 9.15])
}

///|
fn freight_head() -> @tsl.Node {
  @tsl.vec2_of([38.0, 16.20])
}

///|
fn freight_opening(pane : @tsl.Node, blur : @tsl.Node) -> @tsl.Node {
  let edges = @tsl.min(pane.sub(freight_sill()), freight_head().sub(pane))
  let pier = @tsl.abs(
    @tsl.fract(freight_head().x().sub(pane.x()).div(8.0).add(0.5)).sub(0.5),
  ).mul(8.0)
  let mut edge = @tsl.min(@tsl.min(edges.x(), edges.y()), pier.sub(0.36))
  edge = @tsl.min(edge, @tsl.abs(pane.x().sub(26.0)).sub(3.9))
  edge = @tsl.min(
    edge,
    @tsl.max(@tsl.abs(pane.x().sub(10.0)).sub(3.95), pane.y().sub(13.65)),
  )
  edge = @tsl.min(
    edge,
    @tsl.max(@tsl.abs(pane.x().sub(2.0)).sub(3.95), pane.y().sub(11.85)),
  )
  @tsl.smoothstep(blur.negate(), blur, edge)
}

///|
/// The low sills bounce light onto the wall foot. Direct sunlight passes
/// through the glazing above them, including the transoms over the winch and the loading recess.
fn apply_freight_daylight(
  world_pos : @tsl.Node,
  inner_model : @tsl.LightingModel,
  reflected_light : @tsl.ReflectedLight,
  builder : @tsl.NodeBuilder,
) -> Unit {
  let hall_edge = @tsl.min(
    world_pos.sub(freight_min()),
    freight_max().sub(world_pos),
  ).to_var()
  @tsl.if_(@tsl.all(hall_edge.greater_than(@tsl.vec3(0.0))), fn() {
    let shelter = @tsl.smoothstep(
        0.0,
        2.5,
        @tsl.min(hall_edge.x(), hall_edge.z()),
      )
      .mul(@tsl.smoothstep(0.0, 0.45, hall_edge.y()))
      .to_var()
    reflected_light.direct_diffuse.mul_assign(shelter.mul(0.27).one_minus())
    reflected_light.indirect_diffuse.mul_assign(
      @tsl.mix(@tsl.vec3(1.0), @tsl.vec3_of([0.63, 0.51, 0.46]), shelter),
    )
    reflected_light.indirect_specular.mul_assign(shelter.mul(0.30).one_minus())
    let run = world_pos.x().sub(-143.985).to_var()
    let pane = world_pos.zy().add(freight_sun().zy().mul(run)).to_var()
    let bounce = @tsl.exp(@tsl.abs(run).mul(-0.08)).mul(
      @tsl.smoothstep(
        -2.0,
        2.0,
        @tsl.min(
          pane.x().sub(freight_sill().x()),
          freight_head().x().sub(pane.x()),
        ),
      ),
    )
    reflected_light.indirect_diffuse.add_assign(
      @tsl.diffuse_color
      .rgb()
      .mul(@tsl.vec3_of([0.32, 0.18, 0.09]))
      .mul(bounce)
      .mul(shelter),
    )
    @tsl.if_(run.greater_than(-0.7).and_(run.less_than(34.0)), fn() {
      let bay_light = freight_opening(
        @tsl.vec2_of([pane.x(), freight_sill().y().add(0.7)]),
        @tsl.float(0.45),
      )
      let sill_bounce = @tsl.exp(@tsl.abs(run).mul(-0.23)).mul(bay_light)
      reflected_light.indirect_diffuse.add_assign(
        @tsl.diffuse_color
        .rgb()
        .mul(@tsl.vec3_of([1.65, 1.03, 0.56]))
        .mul(sill_bounce),
      )
      let blur = @tsl.max(run, 0.0).mul(0.007).add(0.045).to_var()
      let opening = freight_opening(pane, blur).to_var()
      let spacing = 8.0 / 6.0
      let jamb = @tsl.abs(
        @tsl.fract(freight_head().x().sub(pane.x()).div(spacing).add(0.5)).sub(
          0.5,
        ),
      ).mul(spacing)
      let sash = @tsl.min(
        jamb.sub(0.075),
        @tsl.min(
          @tsl.min(@tsl.abs(pane.y().sub(11.12)), @tsl.abs(pane.y().sub(13.12))),
          @tsl.abs(pane.y().sub(14.84)),
        ).sub(0.08),
      )
      let frame = @tsl.mix(
        0.13,
        1.0,
        @tsl.smoothstep(blur.negate(), blur, sash),
      )
      @tsl.if_(opening.greater_than(0.0), fn() {
        let dir = @tsl.normalize(
          @tsl.camera_view_matrix.mul(@tsl.vec4_of([freight_sun(), 0.0])).xyz(),
        )
        let color = @tsl.vec3_of([23.0, 14.2, 7.8]).mul(opening).mul(frame)
        let original_spec = reflected_light.direct_specular.to_var()
        let light_data = @tsl.LightData::direct(dir, color)
        light_data.reflected_light = Some(reflected_light)
        inner_model.direct(@core.JsValue::of(light_data), builder)
        reflected_light.direct_specular.assign(
          @tsl.mix(original_spec, reflected_light.direct_specular, 0.055),
        )
      })
      |> ignore
    })
    |> ignore
  })
  |> ignore
}

///|
/// Only the part of the sightline inside the hall contributes dust. Parallel
/// overhead rays start on the camera plane, just like the perspective rays.
fn apply_freight_haze(outgoing : @tsl.Node, world_pos : @tsl.Node) -> Unit {
  let is_ortho = @tsl.camera_projection_matrix[3].w().equal(1.0)
  let forward = @tsl.camera_world_matrix[2].xyz().negate()
  let ortho_start = world_pos.sub(
    forward.mul(@tsl.dot(world_pos.sub(@tsl.camera_position), forward)),
  )
  let ray_start = @tsl.select(
    is_ortho,
    ortho_start,
    else_node=@tsl.camera_position,
  ).to_var()
  let overlaps = @tsl.all(
    @tsl.max(ray_start, world_pos).greater_than(freight_min()),
  ).and_(@tsl.all(@tsl.min(ray_start, world_pos).less_than(freight_max())))
  @tsl.if_(overlaps, fn() {
    let ray = world_pos.sub(ray_start).to_var()
    let divisor = @tsl.mix(
      @tsl.min(ray, @tsl.vec3(-0.0001)),
      @tsl.max(ray, @tsl.vec3(0.0001)),
      @tsl.step(@tsl.vec3(0.0), ray),
    )
    let a = freight_min().sub(ray_start).div(divisor)
    let b = freight_max().sub(ray_start).div(divisor)
    let lo = @tsl.min(a, b)
    let hi = @tsl.max(a, b)
    let enter = @tsl.max(0.0, @tsl.max(lo.x(), @tsl.max(lo.y(), lo.z()))).to_var()
    let leave = @tsl.min(1.0, @tsl.min(hi.x(), @tsl.min(hi.y(), hi.z()))).to_var()
    @tsl.if_(leave.greater_than(enter), fn() {
      let path = leave.sub(enter).mul(@tsl.length(ray))
      let mid = ray_start.add(ray.mul(leave.add(enter).mul(0.5)))
      let pane = mid.zy().add(freight_sun().zy().mul(mid.x().sub(-143.985)))
      let edge = @tsl.min(pane.sub(freight_sill()), freight_head().sub(pane))
      let lit = @tsl.smoothstep(-4.0, 0.65, @tsl.min(edge.x(), edge.y())).to_var()
      let towards_windows = @tsl.max(
        0.0,
        @tsl.dot(@tsl.normalize(ray), @tsl.normalize(freight_sun())),
      )
      let air = @tsl.mix(
        @tsl.vec3_of([0.32, 0.25, 0.18]),
        @tsl.vec3_of([1.12, 0.77, 0.42]),
        lit.mul(towards_windows.mul(0.55).add(0.45)),
      )
      let haze = @tsl.exp(lit.mul(0.0014).add(0.0022).negate().mul(path)).one_minus()
      outgoing.assign(@tsl.mix(outgoing, air, haze))
    })
    |> ignore
  })
  |> ignore
}
