///|
/// Whitespace gobbling modes supported by the VTL parser.
///
/// - `Lines` (default in Apache Velocity 2.x): when a directive occupies a line
///   with only horizontal whitespace before it and optional horizontal whitespace
///   + newline after it, that surrounding whitespace and trailing newline are gobbled.
/// - `None`: preserves all whitespace verbatim.
/// - `Structured`: behaves like `Lines` and additionally strips one level of
///   block indentation when directives are nested.
#derive(Eq, Debug)
pub(all) enum SpaceGobbling {
  Lines
  Bc
  None
  Structured
}

///|
/// Return true if `ch` is horizontal whitespace (`' '` or `'\t'`).
fn is_hspace(ch : Char) -> Bool {
  ch == ' ' || ch == '\t'
}

///|
/// Check whether the tail of `nodes` since the last newline consists exclusively
/// of horizontal whitespace. If so, return the number of trailing whitespace chars
/// in the last `Text` node (or `Some(0)` if at start of block / right after `\n`).
fn trailing_line_indent(nodes : Array[@ast.Node]) -> Int32? {
  if nodes.is_empty() {
    return Some(0)
  }
  match nodes[nodes.length() - 1] {
    @ast.Text(s) => {
      let chars = s.to_array()
      let mut i = chars.length() - 1
      let mut count = 0
      while i >= 0 {
        let ch = chars[i]
        if ch == '\n' {
          return Some(count)
        } else if is_hspace(ch) {
          count = count + 1
          i = i - 1
        } else {
          return None
        }
      }
      // Entire last Text node was horizontal whitespace; only gobble if it's the
      // first node in this block or preceded by a comment/directive that ended a line.
      if nodes.length() == 1 {
        Some(count)
      } else {
        match nodes[nodes.length() - 2] {
          @ast.Comment
          | @ast.SetDirective(_, _)
          | @ast.IfDirective(_, _)
          | @ast.ForeachDirective(_, _, _, _)
          | @ast.MacroDefDirective(_, _, _)
          | @ast.DefineDirective(_, _)
          | @ast.BreakDirective
          | @ast.StopDirective => Some(count)
          _ => None
        }
      }
    }
    @ast.Comment
    | @ast.SetDirective(_, _)
    | @ast.IfDirective(_, _)
    | @ast.ForeachDirective(_, _, _, _)
    | @ast.MacroDefDirective(_, _, _)
    | @ast.DefineDirective(_, _)
    | @ast.BreakDirective
    | @ast.StopDirective => Some(0)
    _ => None
  }
}

///|
/// Strip `count` trailing characters from the last `Text` node in `nodes`.
fn strip_trailing_chars(nodes : Array[@ast.Node], count : Int32) -> Unit {
  if count <= 0 || nodes.is_empty() {
    return
  }
  let last_idx = nodes.length() - 1
  match nodes[last_idx] {
    @ast.Text(s) => {
      let chars = s.to_array()
      let keep = chars.length() - count
      if keep <= 0 {
        ignore(nodes.pop())
      } else {
        let buf = StringBuilder()
        for i = 0; i < keep; i = i + 1 {
          buf.write_char(chars[i])
        }
        nodes[last_idx] = @ast.Text(buf.to_string())
      }
    }
    _ => ()
  }
}
