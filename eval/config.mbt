///|
/// Callback used by `#include` and `#parse` to load external templates by name.
pub type TemplateLoader = (String) -> String?

///|
/// Configuration options for the VTL `Engine`.
#derive(Eq, Debug)
pub(all) struct EngineConfig {
  /// When `true` (`runtime.strict_mode`), undefined references raise `StrictReferenceError`.
  strict_mode : Bool
  /// When `true` (`velocimacro.arguments.strict`), macro arity mismatches raise `MacroArityError`.
  strict_macro_args : Bool
  /// Whitespace gobbling mode (default `Lines`, matching Apache Velocity 2.x).
  space_gobbling : @parser.SpaceGobbling
  /// Maximum nesting depth for `#parse` to prevent infinite recursion.
  max_parse_depth : Int32
  /// Maximum nesting depth for `#macro` calls.
  max_macro_depth : Int32
  /// Maximum nesting depth for `#evaluate` calls.
  max_evaluate_depth : Int32
}

///|
/// Default VTL engine configuration (non-strict mode, `lines` whitespace gobbling).
pub fn EngineConfig::default() -> EngineConfig {
  {
    strict_mode: false,
    strict_macro_args: false,
    space_gobbling: @parser.SpaceGobbling::Lines,
    max_parse_depth: 20,
    max_macro_depth: 50,
    max_evaluate_depth: 20,
  }
}

///|
/// Strict-mode VTL engine configuration (`runtime.strict_mode = true`).
pub fn EngineConfig::strict() -> EngineConfig {
  { ..EngineConfig::default(), strict_mode: true, strict_macro_args: true, }
}
