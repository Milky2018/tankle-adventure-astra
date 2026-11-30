///|
#derive(@json.ToJson, @json.FromJson)
priv struct StyleSettings {
  shading : Double
  ink : Double
  shadow_cool : Double
  vibrancy : Double
  paper_grain : Double
}

///|
fn StyleSettings::new() -> StyleSettings {
  {
    shading: 1.0,
    ink: 1.0,
    shadow_cool: 1.0,
    vibrancy: 1.05,
    paper_grain: 1.0,
  }
}

///|
fn format_two_decimals(v : Double) -> String {
  let rounded = (v * 100.0).round().to_int()
  let whole = rounded / 100
  let frac = (rounded % 100).abs()
  let pad = if frac < 10 { "0" } else { "" }
  "\{whole}.\{pad}\{frac}"
}

///|
fn Session::apply_style(self : Session) -> Unit {
  let s = self.settings.style
  self.view.set_style(
    s.shading,
    s.ink,
    s.shadow_cool,
    s.vibrancy,
    s.paper_grain,
  )
  for
    (id, value) in [
      ("shading", s.shading),
      ("ink", s.ink),
      ("shadow-cool", s.shadow_cool),
      ("vibrancy", s.vibrancy),
      ("paper-grain", s.paper_grain),
    ] {
    @host.text("style-" + id + "-value", format_two_decimals(value))
  }
  self.redraw = true
}

///|
fn Session::show_style(self : Session) -> Unit {
  let s = self.settings.style
  for
    (id, value) in [
      ("shading", s.shading),
      ("ink", s.ink),
      ("shadow-cool", s.shadow_cool),
      ("vibrancy", s.vibrancy),
      ("paper-grain", s.paper_grain),
    ] {
    @host.set_value("style-" + id, value.to_string())
  }
  self.apply_style()
}

///|
fn Session::mount_style(self : Session) -> Unit {
  self.show_style()
  for id in ["shading", "ink", "shadow-cool", "vibrancy", "paper-grain"] {
    @host.on_change("style-" + id, fn() {
      self.settings.style = {
        shading: @host.setting_number("style-shading"),
        ink: @host.setting_number("style-ink"),
        shadow_cool: @host.setting_number("style-shadow-cool"),
        vibrancy: @host.setting_number("style-vibrancy"),
        paper_grain: @host.setting_number("style-paper-grain"),
      }
      self.apply_style()
      self.settings.save()
    })
  }
}
