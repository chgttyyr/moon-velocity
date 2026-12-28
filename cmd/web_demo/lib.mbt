///|
/// Parse a single value literal from the playground's `key=value` panel.
fn parse_var_value(raw : String) -> @velocity.Value {
  let s = raw.trim().to_owned()
  if s == "true" {
    return @velocity.Value::Bool(true)
  }
  if s == "false" {
    return @velocity.Value::Bool(false)
  }
  if s.has_prefix("[") && s.has_suffix("]") && s.length() >= 2 {
    let inner = s[1:s.length() - 1].to_owned()
    let items : Array[@velocity.Value] = []
    if !inner.trim().is_empty() {
      for part in inner.split(",") {
        let p = part.trim().to_owned()
        if !p.is_empty() {
          items.push(parse_var_value(p))
        }
      }
    }
    return @velocity.Value::List(items)
  }
  // Try integer parsing
  let mut is_int = !s.is_empty()
  let mut neg = false
  let mut acc = 0L
  let mut started = false
  for ch in s {
    if !started && ch == '-' {
      neg = true
      started = true
    } else if ch >= '0' && ch <= '9' {
      started = true
      acc = acc * 10L + (ch.to_int() - '0'.to_int()).to_int64()
    } else {
      is_int = false
      break
    }
  }
  if is_int && !(neg && s.length() == 1) {
    return @velocity.Value::Int(if neg { -acc } else { acc })
  }
  @velocity.Value::Str(s)
}

///|
/// Built-in demo template loader so `#include` and `#parse` work live in the browser.
fn demo_loader(name : String) -> String? {
  match name {
    "header.vm" => Some("=== MoonBit VTL Playground Report ===\n")
    "footer.vm" => Some("-- Rendered by chgttyyr/velocity (pure MoonBit) --")
    "badge.vm" => Some("[#${item}]")
    _ => None
  }
}

///|
/// Render a VTL template from the browser playground.
/// Returns `"OK:" + output` on success, or `"ERR:" + message` on error.
#export_name("render_playground")
pub fn render_playground(
  template : String,
  vars_text : String,
  strict : Bool,
  gobbling_name : String,
) -> String {
  let ctx = @velocity.Context::new()
  for line_view in vars_text.split("\n") {
    let line = line_view.trim().to_owned()
    if line.is_empty() || line.has_prefix("#") {
      continue
    }
    match line.find("=") {
      Some(idx) => {
        let key = line[0:idx].trim().to_owned()
        let val_str = line[idx + 1:].to_owned()
        if !key.is_empty() {
          ctx.set(key, parse_var_value(val_str))
        }
      }
      None => ()
    }
  }
  let space_gobbling = match gobbling_name {
    "structured" => @velocity.SpaceGobbling::Structured
    "bc" => @velocity.SpaceGobbling::Bc
    "none" => @velocity.SpaceGobbling::None
    _ => @velocity.SpaceGobbling::Lines
  }
  let cfg : @velocity.EngineConfig = {
    ..@velocity.EngineConfig::default(),
    strict_mode: strict,
    space_gobbling,
  }
  let eng = @velocity.Engine::new(config=cfg)
  let rendered = eng.render(template, ctx, loader=demo_loader) catch {
    err => return "ERR:\{err}"
  }
  "OK:\{rendered}"
}
