///|
/// Minimal VTL command-line renderer.
///
/// Usage:
///   vtl_cli --template "<vtl>" [--var key=value ...] [--strict] [--gobble lines|bc|none]
fn parse_kv(arg : String) -> (String, String)? {
  match arg.find("=") {
    Some(idx) => {
      let k = arg[0:idx].to_owned()
      let v = arg[idx + 1:].to_owned()
      Some((k, v))
    }
    None => None
  }
}

///|
fn main {
  let args = @env.args()
  let mut template_str : String? = None
  let mut strict_mode = false
  let mut gobbling = @velocity.SpaceGobbling::Lines
  let ctx = @velocity.Context::new()

  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--strict" {
      strict_mode = true
      i = i + 1
    } else if a == "--template" && i + 1 < args.length() {
      template_str = Some(args[i + 1])
      i = i + 2
    } else if a == "--var" && i + 1 < args.length() {
      match parse_kv(args[i + 1]) {
        Some((k, v)) => ctx.set(k, @velocity.Value::Str(v))
        None => println("Warning: ignored invalid --var '\{args[i + 1]}'")
      }
      i = i + 2
    } else if a == "--gobble" && i + 1 < args.length() {
      gobbling = match args[i + 1] {
        "bc" => @velocity.SpaceGobbling::Bc
        "none" => @velocity.SpaceGobbling::None
        "structured" => @velocity.SpaceGobbling::Structured
        _ => @velocity.SpaceGobbling::Lines
      }
      i = i + 2
    } else {
      i = i + 1
    }
  }

  let src = match template_str {
    Some(s) => s
    None => {
      println(
        "Usage: vtl_cli --template \"<vtl>\" [--var key=value ...] [--strict] [--gobble lines|bc|none]",
      )
      return
    }
  }

  let cfg : @velocity.EngineConfig = {
    ..@velocity.EngineConfig::default(),
    strict_mode,
    space_gobbling: gobbling,
  }
  let eng = @velocity.Engine::new(config=cfg)
  let out = eng.render(src, ctx) catch {
    err => {
      println("ERROR: \{err}")
      return
    }
  }
  println(out)
}
