///|
/// Re-export core VTL value, object, error, and context types.
pub using @value {
  type Value,
  trait VtlObject,
  type VtlError,
  type Context,
  type Pos,
}

///|
/// Re-export compiled template AST type.
pub using @ast {type Template}

///|
/// Re-export whitespace gobbling modes and `parse`.
pub using @parser {type SpaceGobbling, parse}

///|
/// Re-export VTL engine, configuration, and template loader callback.
pub using @eval {type Engine, type EngineConfig, type TemplateLoader}

///|
/// Render a VTL template string with default configuration (non-strict, `lines` gobbling).
pub fn render(
  source : String,
  ctx : @value.Context,
  loader? : @eval.TemplateLoader,
) -> String raise @value.VtlError {
  @eval.Engine::new().render(source, ctx, loader?)
}

///|
/// Render a VTL template string in strict reference mode (`runtime.strict_mode = true`).
pub fn render_strict(
  source : String,
  ctx : @value.Context,
  loader? : @eval.TemplateLoader,
) -> String raise @value.VtlError {
  @eval.Engine::new(config=@eval.EngineConfig::strict()).render(
    source,
    ctx,
    loader?,
  )
}
