///|
fn Effects::mark_shell(self : Effects, at : @sim.Vec3) -> Unit {
  let center = at.add({ x: 0, y: 0.12, z: 0, })
  for i in 0..<12 {
    let a = i.to_double() * @math.PI / 6
    let b = a + @math.PI / 10
    let r = @sim.HostileBlastRadius
    self.strokes.stroke(
      center.add({ x: r * @math.sin(a), y: 0, z: r * @math.cos(a), }),
      center.add({ x: r * @math.sin(b), y: 0, z: r * @math.cos(b), }),
      0.10,
      0xff9057,
    )
  }
}

///|
fn Effects::enemy_signals(self : Effects, game : @sim.Game) -> Unit {
  for e in game.enemies {
    guard e.on_field() && e.phase is Warn(plan) else { continue }
    let pulse = 0.65 + 0.25 * @math.sin(e.warning_age * 18)
    match plan {
      Fire(Lob) => {
        for target in @sim.barrage_targets(e.position(), e.lock) {
          self.mark_shell(target.position)
        }
        if e.second_lock is Some(lock) {
          for target in @sim.barrage_targets(e.position(), lock) {
            self.mark_shell(target.position)
          }
        }
      }
      Fire(ChargeAttack) => {
        let forward = @sim.Vec3::{
          x: @math.sin(e.aim),
          y: 0,
          z: @math.cos(e.aim),
        }
        let side = @sim.Vec3::{ x: forward.z, y: 0, z: -forward.x, }
        for i in 0..<3 {
          let tip = e
            .position()
            .add(forward.scale(e.radius + 1.4 + i.to_double() * 1.7))
          if game.world.support(tip.x, tip.z, e.y, e.afloat) is Some(floor) {
            let tip = { ..tip, y: floor.height + 0.12, }
            let back = tip.sub(forward.scale(0.58))
            self.strokes.stroke(back.sub(side.scale(0.53)), tip, 0.10, 0xf4c273)
            self.strokes.stroke(tip, back.add(side.scale(0.53)), 0.10, 0xf4c273)
          }
        }
      }
      Volley(pattern, sources) => {
        for target in e.impact_pattern(pattern.kind) {
          self.mark_shell(target.position)
        }
        for source in sources {
          let pose = match source {
            Some(i) => e.parts[i].weapon_pose
            None => e.weapon_pose
          }
          if pose is Some(p) {
            self.light.puff(p.muzzle, 1.2, 1.2, pulse, 0xffc778)
          }
        }
      }
      _ =>
        if e.weapon_pose is Some(p) {
          if plan is Fire(RailAttack) {
            self.strokes.stroke(p.muzzle, e.lock, 0.035, 0xf65146)
          }
          let hue = if plan is Aid(_) { 0xa5dfb4 } else { 0xffc778 }
          self.light.puff(p.muzzle, 1.25, 1.25, pulse, hue)
        } else if plan is Fire(SuctionAttack) {
          let nose = e
            .position()
            .add({
              x: @math.sin(e.aim) * e.radius,
              y: 1.2,
              z: @math.cos(e.aim) * e.radius,
            })
          self.light.puff(nose, 1.2, 0.6, pulse, 0xb7d8ae)
        }
    }
  }
  for shot in game.shots {
    if shot.mortar && shot.owner is Some(_) && !shot.captured {
      self.mark_shell(shot.target)
    }
  }
  self.jet_time.set(game.time)
  for beam in game.beams {
    self.weapon_stream(beam, game.time)
  }
  self.jets.finish()
}

///|
fn Effects::weapon_stream(
  self : Effects,
  beam : @sim.Beam,
  time : Double,
) -> Unit {
  guard beam.length > 0 else { return }
  let end = beam.origin.add(beam.direction.scale(beam.length))
  let side = @sim.Vec3::{ x: beam.direction.z, y: 0, z: -beam.direction.x, }
  match beam.kind {
    RailTracer => {
      self.strokes.stroke(beam.origin, end, 0.063, 0xffedbe)
      self.light.puff(beam.origin, 1.7, 1.7, 0.85, 0xffbe76)
    }
    RepairArc => {
      let mut prev = beam.origin
      for i in 1..<=6 {
        let t = i.to_double() / 6
        let flicker = @math.sin(time * 41 + i.to_double() * 7)
        let next = beam.origin
          .lerp(end, t)
          .add(side.scale(if i == 6 { 0 } else { 0.17 * flicker }))
        self.strokes.stroke(prev, next, 0.055, 0xb5e6c5)
        prev = next
      }
      self.light.puff(end, 0.8, 0.8, 0.8, 0xb5e6c5)
    }
    CuttingTorch | FurnaceSweep => {
      let wide = beam.kind is FurnaceSweep
      let pose = self.jets.pose
      pose.position.copy(vector(beam.origin)) |> ignore
      pose.look_at(vector(end))
      pose.scale.set(if wide { 1.2 } else { 1.0 }, 1, beam.length) |> ignore
      self.jets.put(if wide { 0xff6930 } else { 0xff942e })
      self.light.puff(beam.origin, 1.32, 1.32, 0.9, 0xffe8ad)
    }
  }
}

///|
/// A camera-facing slice of the burning jet. The local Z axis runs from the
/// nozzle to the first obstruction. The side profile widens and breaks up downstream.
fn heat_jet_material(time : FloatUniform) -> @core.Material {
  let m = @tsl.NodeMaterial::new()
  m.transparent = true
  m.depth_write = false
  m.side = @core.DoubleSide
  m.force_single_pass = true
  let inst = @tsl.reference_attribute("instanceMatrix", type_="mat4")
  let inst_color = @tsl.reference_attribute("instanceColor", type_="vec3")
  let jet_time = time.node
  let flow_uv_expr = @tsl.vec2_of([
    @tsl.uv().x(),
    @tsl.uv().y().mul(2.0).sub(1.0),
  ])
  let travel_expr = @tsl.uv()
    .x()
    .mul(@tsl.length(@tsl.model_view_matrix.mul(inst)[2].xyz()))
  let vertex_node = @tsl.fn_(fn(_, _) {
    let beam = @tsl.model_view_matrix.mul(inst).to_var()
    let t = @tsl.uv().x()
    let axis = beam[2].xyz()
    let p = beam[3].xyz().add(axis.mul(t)).to_var()
    let raw_across = @tsl.cross(
      @tsl.normalize(axis),
      @tsl.normalize(p.negate()),
    ).to_var()
    let across = @tsl.select(
      @tsl.length(raw_across).greater_than(0.001),
      @tsl.normalize(raw_across),
      else_node=@tsl.vec3_of([1.0, 0.0, 0.0]),
    )
    let travel_local = t.mul(@tsl.length(axis))
    let phase = travel_local.mul(1.8).sub(jet_time.mul(16.0)).to_var()
    let base_spread = @tsl.smoothstep(0.0, 0.68, t)
      .mul(0.82)
      .add(0.13)
      .mul(@tsl.length(beam[0].xyz()))
    let flutter = @tsl.sin(phase)
      .mul(0.18)
      .add(@tsl.sin(phase.mul(1.71)).mul(0.12))
      .mul(t)
      .add(1.0)
    let spread = base_spread.mul(flutter)
    let curl = @tsl.sin(phase.mul(0.64))
      .mul(0.20)
      .add(@tsl.sin(phase.mul(1.12)).mul(0.08))
      .mul(t)
    let y = @tsl.uv().y().mul(2.0).sub(1.0)
    Some(
      @tsl.camera_projection_matrix.mul(
        @tsl.vec4_of([p.add(across.mul(spread.mul(y.add(curl)))), 1.0]),
      ),
    )
  }).call([])
  let flow_uv = flow_uv_expr.to_varying(name="jetFlowUV")
  let travel = travel_expr.to_varying(name="jetTravel")
  let tint = inst_color.to_varying(name="jetTint")
  let fragment_node = @tsl.fn_(fn(_, _) {
    let t = flow_uv.x()
    let y = flow_uv.y()
    let wave = travel.mul(2.1).sub(jet_time.mul(17.0)).to_var()
    let eddy = @tsl.sin(wave.add(y.mul(6.0))).mul(
      @tsl.sin(wave.mul(0.57).sub(y.mul(4.1))),
    )
    let rim = @tsl.abs(y).add(t.mul(0.25).add(0.08).mul(eddy)).to_var()
    let gas = @tsl.smoothstep(0.35, 1.0, rim)
      .one_minus()
      .mul(@tsl.smoothstep(0.76, 1.0, t).one_minus())
    let core = @tsl.smoothstep(0.03, 0.52, rim)
      .one_minus()
      .mul(t.mul(0.88).one_minus())
      .to_var()
    let hot = @tsl.mix(tint, @tsl.vec3_of([1.0, 0.94, 0.65]), core)
    let color = @tsl.mix(
      hot,
      @tsl.vec3_of([0.72, 0.91, 1.0]),
      @tsl.smoothstep(0.015, 0.14, t).one_minus().mul(core),
    )
    Some(@tsl.vec4_of([color, gas.mul(core.mul(0.28).add(0.67))]))
  }).call([])
  let nm = @tsl.NodeMaterial::of(m).unwrap()
  nm.vertex_node = Some(vertex_node)
  nm.fragment_node = Some(fragment_node)
  m
}
