///|
/// Source location in a VTL template (1-based line and column).
#derive(Eq, Debug)
pub struct Pos {
  line : Int32
  col : Int32
}

///|
/// Create a `Pos`.
pub fn Pos::new(line : Int32, col : Int32) -> Pos {
  { line, col, }
}

///|
/// Errors raised during VTL lexing, parsing, or template rendering.
#derive(Eq, Debug)
pub(all) suberror VtlError {
  LexError(Pos, String)
  ParseError(Pos, String)
  StrictReferenceError(String)
  TemplateNotFound(String)
  MacroArityError(String, Int32, Int32)
  MaxDepthExceeded(String, Int32)
  DivisionByZero
  TypeError(String)
  EvalError(String)
}
