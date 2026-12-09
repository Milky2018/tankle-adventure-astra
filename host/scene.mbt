///|
pub fn create_renderer() -> @nodes.Renderer {
  @webgpu.WebGPURenderer::new(
    canvas=@core.JsValue::of(canvas_element("game")),
    antialias=true,
    power_preference="high-performance",
    force_webgl=query("backend") == "webgl",
  )
}
