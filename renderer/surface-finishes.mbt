///|
fn camera_eye_ray(world_pos : @tsl.Node) -> @tsl.Node {
  let is_ortho = @tsl.camera_projection_matrix[3].w().equal(1.0)
  let ortho_dir = @tsl.camera_world_matrix[2].xyz().negate()
  @tsl.select(
    is_ortho,
    ortho_dir,
    else_node=@tsl.normalize(world_pos.sub(@tsl.camera_position)),
  )
}

///|
/// Project the reflected ray onto the walls of the room in which the panorama
/// was captured. Fade back to the ordinary material outside that volume.
fn room_reflection(
  ray : @tsl.Node,
  world_pos : @tsl.Node,
  probe : ReflectionProbe,
  emissive_map : @core.Texture,
) -> @tsl.Node {
  let (cx, cy, cz) = probe.probe_center
  let (min_x, min_y, min_z) = probe.probe_min
  let (max_x, max_y, max_z) = probe.probe_max
  let probe_center = @tsl.vec3_of([cx, cy, cz])
  let probe_min = @tsl.vec3_of([min_x, min_y, min_z])
  let probe_max = @tsl.vec3_of([max_x, max_y, max_z])
  let edge = @tsl.min(world_pos.sub(probe_min), probe_max.sub(world_pos)).to_var()
  let coverage = @tsl.smoothstep(-0.8, 1.3, @tsl.min(edge.x(), edge.z())).mul(
    @tsl.smoothstep(-1.0, 0.0, edge.y()),
  )
  let pos_ray = @tsl.step(@tsl.vec3(0.0), ray).to_var()
  let walls = @tsl.mix(probe_min, probe_max, pos_ray)
  let denom = @tsl.max(@tsl.abs(ray), @tsl.vec3(0.0001)).mul(
    @tsl.mix(@tsl.vec3(-1.0), @tsl.vec3(1.0), pos_ray),
  )
  let travel = walls.sub(world_pos).div(denom).to_var()
  let hit = @tsl.max(
    0.0,
    @tsl.min(travel.x(), @tsl.min(travel.y(), travel.z())),
  )
  let sample_dir = @tsl.normalize(world_pos.add(ray.mul(hit)).sub(probe_center)).to_var()
  let uv = @tsl.vec2_of([
    @tsl.atan(sample_dir.z(), x=sample_dir.x()).mul(0.15915494).add(0.5),
    @tsl.asin(@tsl.clamp(sample_dir.y(), low=-1.0, high=1.0))
    .mul(0.31830989)
    .add(0.5),
  ])
  let rgb = @tsl.texture(emissive_map, uv_node=uv)
    .set_update_matrix(false)
    .rgb()
  @tsl.vec4_of([rgb, coverage])
}

///|
fn apply_wet_floor(
  outgoing : @tsl.Node,
  world_pos : @tsl.Node,
  probe : ReflectionProbe,
  emissive_map : @core.Texture,
) -> Unit {
  let eye = camera_eye_ray(world_pos).to_var()
  let uv = world_pos.xz()
  let wear = @tsl.sin(uv.x().mul(0.48).add(@tsl.sin(uv.y().mul(0.77)))).mul(
    @tsl.sin(uv.y().mul(0.69).sub(uv.x().mul(0.07))),
  )
  let film = @tsl.mix(0.18, 1.0, @tsl.smoothstep(-0.45, 0.39, wear))
  let ripple_n = @tsl.normalize(
    @tsl.vec3_of([
      @tsl.sin(uv.x().mul(1.3)).mul(0.014),
      1.0,
      @tsl.cos(uv.y().mul(1.4)).mul(0.012),
    ]),
  )
  let reflected = @tsl.reflect(eye, ripple_n).to_var()
  let bay = room_reflection(reflected, world_pos, probe, emissive_map).to_var()
  let fresnel = @tsl.pow(@tsl.abs(eye.y()).one_minus(), 2.0).mul(0.90).add(0.10)
  outgoing.assign(
    @tsl.mix(
      outgoing,
      bay.rgb().mul(1.6),
      film.mul(probe.wetness).mul(fresnel).mul(bay.a()),
    ),
  )
}

///|
fn apply_canal_reflection(
  outgoing : @tsl.Node,
  world_pos : @tsl.Node,
  cut : Cutaway,
  probe : ReflectionProbe,
  map : @core.Texture?,
  emissive_map : @core.Texture,
) -> Unit {
  let eye = camera_eye_ray(world_pos).to_var()
  let flow = @tsl.vec2(0.0).to_var()
  let mut idx = cut.current_nodes.length() - 1
  while idx >= 0 {
    let (bounds_u, flow_u) = cut.current_nodes[idx]
    let in_y = @tsl.abs(world_pos.y().sub(flow_u.z())).less_than(0.5)
    let in_x = world_pos
      .x()
      .greater_than_equal(bounds_u.x())
      .and_(world_pos.x().less_than_equal(bounds_u.z()))
    let in_z = world_pos
      .z()
      .greater_than_equal(bounds_u.y())
      .and_(world_pos.z().less_than_equal(bounds_u.w()))
    flow.assign(
      @tsl.select(in_y.and_(in_x).and_(in_z), flow_u.xy(), else_node=flow),
    )
    idx -= 1
  }
  let t = cut.water_time.node
  let p = world_pos.xz().sub(flow.mul(t).mul(0.55)).to_var()
  let swell = @tsl.sin(@tsl.dot(p, @tsl.vec2_of([0.72, 0.40])).add(t.mul(0.93))).to_var()
  let cross_wave = @tsl.cos(
    @tsl.dot(p, @tsl.vec2_of([-0.33, 1.21])).sub(t.mul(1.14)),
  ).to_var()
  let capillary = @tsl.sin(
    @tsl.dot(p, @tsl.vec2_of([2.86, 2.29]))
    .add(cross_wave.mul(1.6))
    .sub(t.mul(1.63)),
  ).to_var()
  let near_detail = @tsl.smoothstep(
    18.0,
    65.0,
    @tsl.distance(world_pos, @tsl.camera_position),
  ).one_minus()
  let water_normal = @tsl.normalize(
    @tsl.vec3_of([
      swell.mul(0.017).add(capillary.mul(0.008).mul(near_detail)),
      1.0,
      cross_wave.mul(0.021).sub(capillary.mul(0.009).mul(near_detail)),
    ]),
  ).to_var()
  let ray = @tsl.reflect(eye, water_normal).to_var()
  let shore = room_reflection(ray, world_pos, probe, emissive_map).to_var()
  let sky_rgb = match map {
    Some(sky_tex) => {
      let sky_uv = @tsl.vec2_of([
        @tsl.atan(ray.z(), x=ray.x()).mul(0.15915494).add(0.5),
        @tsl.asin(@tsl.clamp(ray.y(), low=-1.0, high=1.0))
        .mul(0.31830989)
        .add(0.5),
      ])
      @tsl.texture(sky_tex, uv_node=sky_uv).set_update_matrix(false).rgb()
    }
    None => @tsl.vec3(0.0)
  }
  let scene_light = @tsl.mix(sky_rgb, shore.rgb(), shore.a())
  let fresnel = @tsl.pow(
      @tsl.max(0.0, @tsl.dot(eye.negate(), water_normal)).one_minus(),
      2.1,
    )
    .mul(0.86)
    .add(0.074)
  let water = @tsl.mix(
    @tsl.vec3_of([0.018, 0.061, 0.064]),
    @tsl.vec3_of([0.045, 0.13, 0.113]),
    swell.mul(cross_wave).mul(0.5).add(0.5),
  )
  let drift_foam = @tsl.smoothstep(
    0.69,
    0.91,
    swell.mul(0.48).add(cross_wave.mul(0.34)).add(capillary.mul(0.18)),
  ).mul(@tsl.min(0.30, @tsl.length(flow).mul(0.072)))
  let hull = world_pos.xz().sub(cut.player_node.xz()).to_var()
  let bow = @tsl.vec2_of([
    @tsl.sin(cut.heading.node),
    @tsl.cos(cut.heading.node),
  ]).to_var()
  let behind = @tsl.dot(hull, bow)
    .negate()
    .mul(@tsl.sign(cut.wake_speed.node))
    .to_var()
  let beam = @tsl.abs(@tsl.dot(hull, @tsl.vec2_of([bow.y(), bow.x().negate()])))
  let wake = @tsl.smoothstep(0.0, 1.3, behind)
    .mul(@tsl.smoothstep(2.5, 8.0, behind).one_minus())
    .mul(
      @tsl.smoothstep(0.10, 0.62, @tsl.abs(beam.sub(1.6).sub(behind.mul(0.24)))).one_minus(),
    )
    .mul(@tsl.smoothstep(0.5, 7.0, @tsl.abs(cut.wake_speed.node)))
    .mul(
      @tsl.smoothstep(
        0.25,
        0.8,
        @tsl.abs(world_pos.y().sub(cut.player_node.y())),
      ).one_minus(),
    )
    .mul(capillary.mul(0.28).add(0.55))
  outgoing.assign(
    @tsl.mix(
      @tsl.mix(water, scene_light.mul(1.18), fresnel),
      @tsl.vec3_of([0.50, 0.65, 0.58]),
      @tsl.clamp(drift_foam.add(wake), low=0.0, high=0.58),
    ),
  )
}

///|
fn plume_noise(p : @tsl.Node) -> @tsl.Node {
  let cell = @tsl.floor(p)
  let raw_f = @tsl.fract(p)
  let f = raw_f.mul(raw_f).mul(raw_f.mul(2.0).negate().add(3.0)).to_var()
  let q = @tsl.vec4_of([0.0, 127.1, 311.7, 438.8]).add(
    @tsl.dot(cell, @tsl.vec2_of([127.1, 311.7])),
  )
  let n = @tsl.fract(@tsl.sin(q).mul(43758.5453)).to_var()
  @tsl.mix(@tsl.mix(n.x(), n.y(), f.x()), @tsl.mix(n.z(), n.w(), f.x()), f.y())
}

///|
fn steam_color_node(water_time : @tsl.Node) -> @tsl.Node {
  let plume_uv = @tsl.uv().to_varying(name="plumeUv")
  @tsl.fn_(fn(_, _) {
    let h = plume_uv.y()
    let flow = @tsl.vec2_of([
      plume_uv.x().mul(3.0),
      h.mul(5.0).sub(water_time.mul(0.68)),
    ]).to_var()
    let noise = plume_noise(flow)
      .mul(0.64)
      .add(plume_noise(flow.mul(2.13)).mul(0.36))
    let axis = plume_uv
      .x()
      .sub(0.5)
      .sub(@tsl.sin(h.mul(4.0).sub(water_time.mul(0.64))).mul(0.14).mul(h))
    let width = h.mul(0.42).add(0.045)
    let density = @tsl.smoothstep(width.mul(0.25), width, @tsl.abs(axis))
      .one_minus()
      .mul(@tsl.smoothstep(0.0, 0.13, h))
      .mul(@tsl.smoothstep(0.28, 1.0, h).one_minus())
    let alpha = density.mul(@tsl.smoothstep(0.19, 0.79, noise)).mul(0.85)
    Some(@tsl.vec4_of([0.72, 0.75, 0.70, alpha]))
  }).call([])
}
