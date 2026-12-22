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

///|
pub impl Show for VtlError with fn output(self, logger) {
  match self {
    LexError(p, msg) =>
      logger.write_string("LexError(\{p.line}:\{p.col}): \{msg}")
    ParseError(p, msg) =>
      logger.write_string("ParseError(\{p.line}:\{p.col}): \{msg}")
    StrictReferenceError(r) =>
      logger.write_string("StrictReferenceError: undefined reference '\{r}'")
    TemplateNotFound(name) => logger.write_string("TemplateNotFound: '\{name}'")
    MacroArityError(name, expected, got) =>
      logger.write_string(
        "MacroArityError: #\{name} expects \{expected} args, got \{got}",
      )
    MaxDepthExceeded(kind, limit) =>
      logger.write_string("MaxDepthExceeded: \{kind} exceeded depth \{limit}")
    DivisionByZero => logger.write_string("DivisionByZero")
    TypeError(msg) => logger.write_string("TypeError: \{msg}")
    EvalError(msg) => logger.write_string("EvalError: \{msg}")
  }
}
