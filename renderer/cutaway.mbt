///|
#derive(Debug)
priv enum ApertureRole {
  Uncut
  Ground
  Scenery
}

///|
#derive(Debug)
priv struct CutawayEffect {
  role : ApertureRole
  finish : SurfaceFinish?
  probe : Bool
  hull_fill : Bool
  currents : Int32
  exterior : Bool
}

///|
#derive(FromJson(rename_fields="camelCase"))
priv struct ReflectionProbe {
  probe_center : (Double, Double, Double)
  probe_min : (Double, Double, Double)
  probe_max : (Double, Double, Double)
  wetness : Double
}

///|
struct Cutaway {
  basin : @core.Texture
  roof : FloatUniform
  player : @m3.Vector3
  player_node : @tsl.Node
  sight_length : FloatUniform
  distance : FloatUniform
  exterior_distance : FloatUniform
  water_time : FloatUniform
  wake_speed : FloatUniform
  currents : Array[(@sim.Current, @m3.Vector3)]
  current_nodes : Array[(@tsl.Node, @tsl.Node)]
  heading : FloatUniform
  direction : @m3.Vector3
  direction_node : @tsl.Node
  enabled : FloatUniform
  bounds : Array[@m3.Vector4]
  bounds_nodes : Array[@tsl.Node]
  planes : Array[@m3.Vector4]
  planes_nodes : Array[@tsl.Node]
}

///|
fn Cutaway::new(
  scene : @core.Object3D,
  roof? : FloatUniform,
  basin? : @core.Texture,
  currents~ : Array[@sim.Current] = [],
  player? : PlayerVisual,
) -> Cutaway {
  let player_vec = @m3.Vector3::new(0, -8, 86)
  let direction_vec = @m3.Vector3::new(28, 39.6, 28).normalize()
  let bounds = Array::makei(4, fn(_) { @m3.Vector4::new(0, 0, 0, 0) })
  let planes = Array::makei(4, fn(_) { @m3.Vector4::new(0, 0, 0, 0) })
  let current_entries = currents.map(fn(c) {
    (c, @m3.Vector3::new(c.velocity.x, c.velocity.z, c.y))
  })
  let current_nodes = current_entries.map(fn(entry) {
    let (c, velocity) = entry
    let rect = @m3.Vector4::new(
      c.rect.x,
      c.rect.z,
      c.rect.x + c.rect.w,
      c.rect.z + c.rect.d,
    )
    (@tsl.uniform(rect), @tsl.uniform(velocity))
  })
  let cutaway = {
    basin: basin.unwrap_or_else(() => @core.Texture::new()),
    roof: roof.unwrap_or_else(() => FloatUniform::new(0)),
    water_time: FloatUniform::new(0),
    wake_speed: FloatUniform::new(0),
    currents: current_entries,
    current_nodes,
    heading: FloatUniform::new(0),
    player: player_vec,
    player_node: @tsl.uniform(player_vec),
    sight_length: FloatUniform::new(0),
    distance: FloatUniform::new(230),
    exterior_distance: FloatUniform::new(460),
    direction: direction_vec,
    direction_node: @tsl.uniform(direction_vec),
    enabled: FloatUniform::new(0),
    bounds,
    bounds_nodes: bounds.map(fn(v) { @tsl.uniform(v) }),
    planes,
    planes_nodes: planes.map(fn(v) { @tsl.uniform(v) }),
  }
  let hull_fills : Map[String, FloatUniform] = Map([])
  if player is Some(visual) {
    for entry in visual.materials {
      if entry.material.is_mesh_standard_material() ||
        entry.material.is_mesh_toon_material() {
        hull_fills[entry.material.uuid] = visual.fill_strength
      }
    }
  }
  let registered : Set[String] = Set([])
  scene.traverse(fn(object) {
    if object.kind is Mesh(mesh) && scene_binding(object) != "city/sky" {
      for material in mesh_materials(mesh.material) {
        if registered.contains(material.uuid) ||
          surface_finish(material) is Some(OpticalMirror) {
          continue
        }
        registered.insert(material.uuid) |> ignore
        cutaway.apply(material, hull_fills.get(material.uuid))
      }
    }
  })
  cutaway
}

///|
fn transformed_uv(tex : @core.Texture, uv : @tsl.Node) -> @tsl.Node {
  tex.update_matrix()
  @tsl.uniform(tex.matrix).mul(@tsl.vec3_of([uv, 1.0])).xy()
}

///|
priv struct CityLightingModel {
  inner : @tsl.LightingModel
  finish : SurfaceFinish?
  ao_map : @core.Texture?
  is_standard : Bool
}

///|
impl @tsl.LightingModelClass for CityLightingModel with fn class_name(_) {
  "CityLightingModel"
}

///|
impl @tsl.LightingModelClass for CityLightingModel with fn parent(self) {
  Some(self.inner.class_)
}

///|
impl @tsl.LightingModelClass for CityLightingModel with fn start(
  self,
  _model,
  builder,
) {
  self.inner.start(builder)
  guard @tsl.NodeContext::reflected_light(builder.context)
    is Some(reflected_light) else {
    return
  }
  let world_pos = @tsl.position_world
  // The atlas packs one plan of window light per eight-metre storey. Ramps
  // blend adjacent plans while the material continues to receive live shadows.
  if self.finish is Some(Paving) && self.ao_map is Some(ao_tex) {
    let ao_uv = transformed_uv(ao_tex, world_pos.xz())
    let level = @tsl.clamp(world_pos.y().add(56.0).div(8.0), low=0.0, high=12.0).to_var()
    let lower = @tsl.floor(level).to_var()
    let upper = @tsl.min(lower.add(1.0), 12.0).to_var()
    let chart = @tsl.clamp(ao_uv, low=0.001, high=0.999).to_var()
    let lo_tile = @tsl.vec2_of([
      @tsl.mod(lower, 4.0),
      @tsl.floor(lower.div(4.0)),
    ]).to_var()
    let hi_tile = @tsl.vec2_of([
      @tsl.mod(upper, 4.0),
      @tsl.floor(upper.div(4.0)),
    ]).to_var()
    let lo = chart.add(lo_tile).mul(0.25)
    let hi = chart.add(hi_tile).mul(0.25)
    let blend = @tsl.fract(level).to_var()
    let daylight = @tsl.mix(
      @tsl.texture(ao_tex, uv_node=lo).set_update_matrix(false).rgb(),
      @tsl.texture(ao_tex, uv_node=hi).set_update_matrix(false).rgb(),
      blend,
    ).to_var()
    reflected_light.direct_diffuse.mul_assign(
      @tsl.smoothstep(@tsl.vec3(0.14), @tsl.vec3(0.87), daylight)
      .mul(1.34)
      .add(0.32),
    )
    reflected_light.indirect_diffuse.mul_assign(daylight.mul(0.75).add(0.77))
    let eye_ray = @tsl.normalize(world_pos.sub(@tsl.camera_position)).to_var()
    let reflected_chart = @tsl.clamp(
      chart.add(
        eye_ray
        .xz()
        .mul(@tsl.vec2_of([0.009, 0.014]))
        .div(@tsl.max(0.28, @tsl.abs(eye_ray.y()))),
      ),
      low=0.001,
      high=0.999,
    ).to_var()
    let lo_glaze = @tsl.texture(
        ao_tex,
        uv_node=reflected_chart.add(lo_tile).mul(0.25),
      )
      .set_update_matrix(false)
      .rgb()
    let hi_glaze = @tsl.texture(
        ao_tex,
        uv_node=reflected_chart.add(hi_tile).mul(0.25),
      )
      .set_update_matrix(false)
      .rgb()
    let glazed = @tsl.mix(lo_glaze, hi_glaze, blend)
    let sheen = @tsl.pow(@tsl.abs(eye_ray.y()).one_minus(), 2.0).mul(
      @tsl.smoothstep(0.04, 0.36, @tsl.diffuse_color.r()).mul(0.7).add(0.30),
    )
    reflected_light.indirect_specular.add_assign(
      @tsl.smoothstep(@tsl.vec3(0.36), @tsl.vec3(0.97), glazed)
      .mul(sheen)
      .mul(0.32),
    )
  }
  if self.is_standard {
    apply_freight_daylight(world_pos, self.inner, reflected_light, builder)
    apply_proving_daylight(world_pos, self.inner, reflected_light, builder)
  }
}

///|
priv struct CityMaterialClass {
  inner : &@tsl.NodeMaterialClass
  cutaway : Cutaway
  effect : CutawayEffect
  reflection : ReflectionProbe?
  hull_fill : FloatUniform?
}

///|
impl @tsl.NodeMaterialClass for CityMaterialClass with fn class_name(_) {
  "CityMaterialClass"
}

///|
impl @tsl.NodeMaterialClass for CityMaterialClass with fn parent(self) {
  Some(self.inner)
}

///|
impl @tsl.NodeMaterialClass for CityMaterialClass with fn setup_ambient_occlusion(
  self,
  material,
  builder,
) {
  if self.effect.finish is Some(Paving) {
    return
  }
  self.inner.setup_ambient_occlusion(material, builder)
}

///|
impl @tsl.NodeMaterialClass for CityMaterialClass with fn setup_lighting_model(
  self,
  material,
  builder,
) {
  let base = self.inner.setup_lighting_model(material, builder)
  match base {
    Some(inner) if material.is_mesh_standard_material() ||
      self.effect.finish is Some(Paving) =>
      Some(
        @tsl.LightingModel::new(class_=CityLightingModel::{
          inner,
          finish: self.effect.finish,
          ao_map: material.ao_map,
          is_standard: material.is_mesh_standard_material(),
        }),
      )
    _ => base
  }
}

///|
impl @tsl.NodeMaterialClass for CityMaterialClass with fn setup_lighting(
  self,
  material,
  builder,
) {
  let lit = self.inner.setup_lighting(material, builder)
  let cut = self.cutaway
  let effect = self.effect
  let reflection = self.reflection
  let hull_fill = self.hull_fill
  let render_distance = if effect.exterior {
    cut.exterior_distance.node
  } else {
    cut.distance.node
  }
  @tsl.fn_(fn(_, _) {
    let world_pos = @tsl.position_world
    let offset_from_player = world_pos.sub(cut.player_node).to_var()
    @tsl.dot(offset_from_player, offset_from_player)
    .greater_than(render_distance.mul(render_distance))
    .discard()
    let outgoing = lit.to_var()
    if hull_fill is Some(fill) {
      apply_hull_fill(outgoing, fill.node)
    } else if effect.finish is Some(EnemyEnamel) {
      // Preserve the moulded relief in shadow. Blue induction strips keep their
      // local colour even when the hull is lit only by the workshop skylights.
      let v_color = @tsl.vertex_color().rgb().to_var()
      let induction = @tsl.smoothstep(0.20, 0.46, v_color.b().sub(v_color.r())).mul(
        @tsl.smoothstep(0.08, 0.26, v_color.b().sub(v_color.g())),
      )
      let pigment = @tsl.max(v_color.r(), @tsl.max(v_color.g(), v_color.b()))
      let base_diffuse = @tsl.material_reference("color", "color")
      outgoing.sub_assign(@tsl.emissive.mul(pigment.one_minus().mul(0.58)))
      outgoing.add_assign(
        @tsl.diffuse_color
        .rgb()
        .mul(0.42)
        .add(v_color.mul(base_diffuse).mul(induction.mul(0.64).add(0.12))),
      )
    } else if effect.finish is Some(Glass) {
      let edge = @tsl.abs(
        @tsl.dot(@tsl.normal_view, @tsl.position_view_direction),
      ).one_minus()
      @tsl.diffuse_color
      .a()
      .assign(
        @tsl.min(0.67, @tsl.diffuse_color.a().add(edge.mul(edge).mul(0.42))),
      )
    } else if !(effect.role is Uncut) {
      @tsl.if_(cut.enabled.node.greater_than(0.0), fn() {
        let delta = world_pos
          .sub(cut.player_node)
          .sub(@tsl.vec3_of([0.0, 1.3, 0.0]))
          .to_var()
        let view_dir = cut.direction_node
        let along = @tsl.dot(delta, view_dir).to_var()
        let projection = cut.sight_length.node.div(
          @tsl.max(0.10, cut.sight_length.node.sub(along)),
        )
        let radial = delta.sub(view_dir.mul(along)).mul(projection).to_var()
        let right = @tsl.normalize(
          @tsl.vec3_of([view_dir.z(), 0.0, view_dir.x().negate()]),
        ).to_var()
        let up = @tsl.cross(view_dir, right).to_var()
        let hull = @tsl.vec3_of([
          @tsl.sin(cut.heading.node),
          0.0,
          @tsl.cos(cut.heading.node),
        ])
        let half_width = @tsl.abs(@tsl.dot(right, hull)).mul(0.52).add(1.5)
        let half_height = @tsl.abs(view_dir.y()).mul(0.7).add(1.05)
        let projected = @tsl.abs(
          @tsl.vec2_of([@tsl.dot(radial, right), @tsl.dot(radial, up)]),
        )
        let silhouette = @tsl.length(
          @tsl.max(
            projected.sub(@tsl.vec2_of([half_width, half_height]).mul(0.70)),
            @tsl.vec2(0.0),
          ),
        )
        let cut_amount = @tsl.smoothstep(0.32, 0.62, silhouette)
          .one_minus()
          .mul(@tsl.step(0.05, along))
          .mul(@tsl.step(along, cut.sight_length.node))
          .to_var()
        if effect.role is Ground {
          let support_keep = @tsl.float(0.0).to_var()
          for i in 0..<4 {
            let b = cut.bounds_nodes[i]
            let plane = cut.planes_nodes[i]
            let within = @tsl.step(b.x().sub(0.02), world_pos.x())
              .mul(@tsl.step(world_pos.x(), b.z().add(0.02)))
              .mul(@tsl.step(b.y().sub(0.02), world_pos.z()))
              .mul(@tsl.step(world_pos.z(), b.w().add(0.02)))
            let height = plane
              .x()
              .add(
                plane
                .y()
                .mul(
                  @tsl.clamp(
                    world_pos.z().sub(b.y()),
                    low=0.0,
                    high=b.w().sub(b.y()),
                  ),
                ),
              )
            let patch = within
              .mul(plane.z())
              .mul(
                @tsl.smoothstep(0.12, 0.3, @tsl.abs(world_pos.y().sub(height))).one_minus(),
              )
            support_keep.assign(@tsl.max(support_keep, patch))
          }
          cut_amount.mul_assign(support_keep.one_minus())
        }
        @tsl.if_(cut_amount.greater_than(0.0), fn() {
          let pixel = @tsl.mod(@tsl.floor(@tsl.screen_coordinate.xy()), 4.0).to_var()
          let low = @tsl.mod(pixel, 2.0).to_var()
          let high = @tsl.floor(pixel.mul(0.5)).to_var()
          let lo = @tsl.mod(low.x().add(low.y()), 2.0).mul(2.0).add(low.y())
          let hi = @tsl.mod(high.x().add(high.y()), 2.0).mul(2.0).add(high.y())
          let threshold = lo.mul(4.0).add(hi).add(0.5).div(16.0)
          cut_amount.mul(0.625).greater_than(threshold).discard()
        })
        |> ignore
      })
      |> ignore
      if effect.finish is Some(SignalDeck) {
        apply_roof_paving_glaze(outgoing, world_pos, cut.roof.node, cut.basin)
      } else if reflection is Some(probe) &&
        material.emissive_map is Some(emissive_map) {
        if effect.finish is Some(Canal) {
          apply_canal_reflection(
            outgoing,
            world_pos,
            cut,
            probe,
            material.map,
            emissive_map,
          )
        } else {
          apply_wet_floor(outgoing, world_pos, probe, emissive_map)
        }
      }
      if effect.role is Ground {
        let ground_delta = world_pos.xz().sub(cut.player_node.xz()).to_var()
        let c_h = @tsl.cos(cut.heading.node)
        let s_h = @tsl.sin(cut.heading.node)
        let local_hull = @tsl.vec2_of([
          @tsl.dot(ground_delta, @tsl.vec2_of([c_h, s_h.negate()])),
          @tsl.dot(ground_delta, @tsl.vec2_of([s_h, c_h])),
        ])
        let outside_hull = @tsl.max(
          @tsl.abs(local_hull).sub(@tsl.vec2_of([0.94, 1.34])),
          @tsl.vec2(0.0),
        ).to_var()
        let contact_shade = @tsl.exp(
          @tsl.dot(outside_hull, outside_hull).mul(-1.8),
        ).mul(
          @tsl.smoothstep(
            0.12,
            1.25,
            @tsl.abs(world_pos.y().sub(cut.player_node.y())),
          ).one_minus(),
        )
        outgoing.mul_assign(contact_shade.mul(0.62).one_minus())
      }
    }
    apply_freight_haze(outgoing, world_pos)
    apply_signal_air(outgoing, world_pos, cut.roof.node, cut.basin)
    Some(outgoing)
  }).call([])
}

///|
fn Cutaway::apply(
  self : Cutaway,
  material : @core.Material,
  hull_fill : FloatUniform?,
) -> Unit {
  guard @tsl.NodeMaterial::of(material) is Some(nm) else { return }
  let render_role = scene_field(material.user_data, "renderRole")
  let role = match render_role {
    Some("floor" | "belt") => Ground
    Some("") | None => Uncut
    Some(_) => Scenery
  }
  let exterior = render_role is Some("enclosure" | "structure" | "backdrop")
  let finish = surface_finish(material)
  let reflection : ReflectionProbe? = if material.emissive_map is Some(_) {
    Some(@json.from_json(material.user_data.to_json())) catch {
      _ => None
    }
  } else {
    None
  }
  let probe = reflection is Some(_)
  let effect : CutawayEffect = {
    role,
    finish,
    probe,
    hull_fill: hull_fill is Some(_),
    currents: if probe && finish is Some(Canal) {
      self.currents.length()
    } else {
      0
    },
    exterior,
  }
  // Custom world-space UV projections and procedural steam color.
  let world_pos = @tsl.position_world
  let mat_color_node = match material.color {
    Some(c) => @tsl.uniform(c)
    None => @tsl.vec3(1.0)
  }
  match finish {
    Some(Vapor) => nm.color_node = Some(steam_color_node(self.water_time.node))
    Some(SignalDeck) => {
      let deck_uv = world_pos.xz().div(@tsl.vec2_of([6.0, 5.0]))
      if material.map is Some(map) {
        let sampled = @tsl.texture(map, uv_node=deck_uv).set_update_matrix(
          false,
        )
        nm.color_node = Some(
          @tsl.vec4_of([mat_color_node.mul(sampled.rgb()), sampled.a()]),
        )
      }
      if material.roughness_map is Some(rmap) &&
        @tsl.MeshStandardNodeMaterial::of(material) is Some(std) {
        std.roughness_node = Some(
          @tsl.float(material.roughness.unwrap_or(1.0)).mul(
            @tsl.texture(rmap, uv_node=deck_uv).set_update_matrix(false).g(),
          ),
        )
      }
      if material.bump_map is Some(bmap) {
        nm.normal_node = Some(
          @tsl.bump_map(
            @tsl.texture(bmap, uv_node=deck_uv).set_update_matrix(false).r(),
            scale_node=@tsl.float(material.bump_scale.unwrap_or(1.0)),
          ),
        )
      }
    }
    Some(Paving | Apron | Masonry | Ironwork) => {
      let raw_uv = match finish {
        Some(Paving) => world_pos.xz()
        Some(Apron) => world_pos.xz().mul(0.30)
        _ => {
          let face = @tsl.abs(@tsl.normalize(@tsl.normal_local)).to_varying(
            name="faceAxis",
          )
          let side_x = @tsl.select(
            face.x().greater_than(face.z()),
            world_pos.z(),
            else_node=world_pos.x(),
          )
          @tsl.select(
            face.y().greater_than(0.6),
            world_pos.xz(),
            else_node=@tsl.vec2_of([side_x, world_pos.y()]),
          )
        }
      }
      if material.map is Some(map) {
        let map_uv = transformed_uv(map, raw_uv)
        let sampled = @tsl.texture(map, uv_node=map_uv).set_update_matrix(false)
        nm.color_node = Some(
          @tsl.vec4_of([mat_color_node.mul(sampled.rgb()), sampled.a()]),
        )
        if finish is Some(Paving | Masonry | Ironwork) &&
          material.normal_map is Some(nmap) {
          let scale = match material.normal_scale {
            Some(s) => @tsl.uniform(s)
            None => @tsl.vec2(1.0)
          }
          nm.normal_node = Some(
            @tsl.normal_map(
              @tsl.texture(nmap, uv_node=map_uv).set_update_matrix(false),
              scale_node=scale,
            ),
          )
        }
      }
    }
    _ => ()
  }
  // Reflection probe materials repurpose emissiveMap as a room panorama, so
  // keep plain emissive colour without sampling emissiveMap as glow.
  if probe {
    let base_emissive = match material.emissive {
      Some(e) => @tsl.uniform(e).mul(material.emissive_intensity.unwrap_or(1.0))
      None => @tsl.vec3(0.0)
    }
    if @tsl.MeshStandardNodeMaterial::of(material) is Some(std) {
      std.emissive_node = Some(base_emissive)
    } else if @tsl.MeshToonNodeMaterial::of(material) is Some(toon) {
      toon.emissive_node = Some(base_emissive)
    }
  }
  nm.class_ = CityMaterialClass::{
    inner: nm.class_,
    cutaway: self,
    effect,
    reflection,
    hull_fill,
  }
  // A compiled node graph retains the textures, UV transforms and probe
  // constants captured above. Only graphs with shared inputs can share a key.
  let key = if probe ||
    finish is Some(Paving | Apron | Masonry | Ironwork | SignalDeck) {
    "tsl-cutaway-material-\{material.uuid}"
  } else {
    "tsl-cutaway-\{@debug.to_string(effect)}"
  }
  material.custom_program_cache_key = Some(() => key)
}

///|
fn Cutaway::update(
  self : Cutaway,
  p : @sim.Player,
  world : @sim.World,
  camera : @core.Object3D,
) -> Unit {
  self.heading.set(p.heading)
  self.player.set(p.x, p.y, p.z) |> ignore
  self.direction.copy(camera.position).sub(self.player) |> ignore
  self.direction.set_y(self.direction.y - 1.3) |> ignore
  self.sight_length.set(self.direction.length())
  self.direction.normalize() |> ignore
  let mut slot = 0
  {
    let decks = world.ground_patches(p)
    for deck in decks {
      if slot >= 4 {
        break
      }
      self.bounds[slot].set(
        deck.rect.x,
        deck.rect.z,
        deck.rect.x + deck.rect.w,
        deck.rect.z + deck.rect.d,
      )
      |> ignore
      self.planes[slot].set(deck.y, deck.rise / deck.rect.d, 1, 0) |> ignore
      slot += 1
    }
  }
  for i in slot..<4 {
    self.planes[i].set_z(0) |> ignore
  }
}

///|
fn smooth(a : Double, b : Double, value : Double) -> Double {
  let t = @sim.clamp((value - a) / (b - a), 0, 1)
  t * t * (3 - 2 * t)
}
