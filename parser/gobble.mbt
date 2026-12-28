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
          | @ast.BreakDirective(_)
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
    | @ast.BreakDirective(_)
    | @ast.StopDirective => Some(0)
    _ => None
  }
}

///|
/// Return the trailing horizontal whitespace string on the current line of `nodes`,
/// or `None` if non-whitespace precedes it on the same line.
fn trailing_line_indent_str(nodes : Array[@ast.Node]) -> String? {
  match trailing_line_indent(nodes) {
    None => None
    Some(0) => Some("")
    Some(count) =>
      match nodes[nodes.length() - 1] {
        @ast.Text(s) => {
          let chars = s.to_array()
          let start = chars.length() - count
          let buf = StringBuilder()
          for i = start; i < chars.length(); i = i + 1 {
            buf.write_char(chars[i])
          }
          Some(buf.to_string())
        }
        _ => Some("")
      }
  }
}

///|
/// Find the leading horizontal whitespace of the first non-blank line in `nodes`.
fn first_line_indent(nodes : Array[@ast.Node]) -> String? {
  for node in nodes {
    match node {
      @ast.Text(s) => {
        let chars = s.to_array()
        let len = chars.length()
        let mut i = 0
        while i < len {
          let start = i
          while i < len && is_hspace(chars[i]) {
            i = i + 1
          }
          if i < len && (chars[i] == '\n' || chars[i] == '\r') {
            i = i + 1
            if i < len && chars[i - 1] == '\r' && chars[i] == '\n' {
              i = i + 1
            }
          } else {
            let buf = StringBuilder()
            for j = start; j < i; j = j + 1 {
              buf.write_char(chars[j])
            }
            return Some(buf.to_string())
          }
        }
      }
      @ast.Comment => ()
      _ => return Some("")
    }
  }
  None
}

///|
/// Strip one leading `extra` indentation prefix from the start of each line in `nodes`
/// (implementing Velocity 2.x `SpaceGobbling::Structured` block dedentation).
fn dedent_structured_body(
  nodes : Array[@ast.Node],
  dir_indent : String,
) -> Unit {
  let body_indent = match first_line_indent(nodes) {
    Some(s) => s
    None => return
  }
  if !body_indent.has_prefix(dir_indent) ||
    body_indent.length() <= dir_indent.length() {
    return
  }
  let extra = body_indent[dir_indent.length():].to_owned()
  let extra_chars = extra.to_array()
  let elen = extra_chars.length()
  if elen == 0 {
    return
  }
  let mut at_line_start = true
  for idx = 0; idx < nodes.length(); idx = idx + 1 {
    match nodes[idx] {
      @ast.Text(s) => {
        let chars = s.to_array()
        let len = chars.length()
        let buf = StringBuilder()
        let mut i = 0
        while i < len {
          if at_line_start && i + elen <= len {
            let mut matched = true
            for k = 0; k < elen; k = k + 1 {
              if chars[i + k] != extra_chars[k] {
                matched = false
                break
              }
            }
            if matched {
              i = i + elen
              at_line_start = false
              continue
            }
          }
          let ch = chars[i]
          buf.write_char(ch)
          at_line_start = ch == '\n'
          i = i + 1
        }
        nodes[idx] = @ast.Text(buf.to_string())
      }
      @ast.Comment => ()
      _ => at_line_start = false
    }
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
