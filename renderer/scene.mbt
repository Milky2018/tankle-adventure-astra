///|
/// Artist-authored Three.js userData is an open JSON object.
fn[T : @json.FromJson] scene_field(data : @core.JsValue, key : String) -> T? {
  let value = data.get(key)
  if value.is_undefined() || value.is_null() {
    None
  } else {
    Some(@json.from_json(value.to_json())) catch {
      _ => None
    }
  }
}

///|
fn scene_binding(object : @core.Object3D) -> String {
  scene_field(object.user_data, "binding").unwrap_or("")
}

///|
#derive(Debug, FromJson(rename_cases="camelCase"))
priv enum SurfaceFinish {
  Paving
  SignalDeck
  Apron
  Masonry
  Ironwork
  Canal
  Vapor
  OpticalMirror
  EnemyEnamel
  Glass
}

///|
fn surface_finish(material : @core.Material) -> SurfaceFinish? {
  scene_field(material.user_data, "surfaceFinish")
}

///|
fn mesh_materials(slot : @core.MaterialSlot) -> Array[@core.Material] {
  match slot {
    Single(material) => [material]
    Multiple(items) => items
  }
}

///|
priv struct FloatUniform {
  node : @tsl.Node
  mut value : Double
}

///|
fn FloatUniform::new(initial : Double) -> FloatUniform {
  { node: @tsl.uniform(initial), value: initial, }
}

///|
fn FloatUniform::set(self : FloatUniform, value : Double) -> Unit {
  self.value = value
  @tsl.InputNode::set_value(self.node, Number(value))
}

///|
fn basic_material(color : Int32) -> @core.Material {
  let material = @tsl.MeshBasicNodeMaterial::new()
  material.color = Some(@m3.Color::from_hex(color))
  material
}

///|
/// Convert imported core materials into their node-material equivalents up front
/// so every subsystem shares the same node material instances and TSL hooks.
fn upgrade_scene_materials(
  scene : @core.Object3D,
  library : @tsl.NodeLibrary,
) -> Unit {
  let converted : Map[String, @core.Material] = Map([])
  fn upgrade(material : @core.Material) -> @core.Material {
    if material.is_node_material() {
      return material
    }
    match converted.get(material.uuid) {
      Some(existing) => existing
      None => {
        let next = library.from_material(material).unwrap_or(material)
        converted[material.uuid] = next
        next
      }
    }
  }
  scene.traverse(fn(node) {
    if node.kind is Mesh(mesh) {
      mesh.material = match mesh.material {
        Single(material) => Single(upgrade(material))
        Multiple(items) => Multiple(items.map(upgrade))
      }
    }
  })
}

///|
pub fn View::present(
  self : View,
  game : @sim.Game,
  queries : @sim.Queries,
  aim : @sim.Vec3,
  dt : Double,
) -> Unit {
  self.update_player(game, dt)
  self.update_belts(game, dt)
  self.update_hives(game, dt)
  self.update_renewal(game, dt)
  self.update_enemies(game, dt)
  self.update_projectiles(game)
  self.update_feeds(game)
  self.update_effects(game, aim, queries)
  self.update_ending(game)
}
