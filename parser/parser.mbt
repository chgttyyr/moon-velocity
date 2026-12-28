///|
/// Internal parser state for VTL templates and expressions.
priv struct Parser {
  chars : Array[Char]
  len : Int32
  mut idx : Int32
  mut line : Int32
  mut col : Int32
  gobbling : SpaceGobbling
}

///|
/// Parse a VTL template string into an `@ast.Template`.
pub fn parse(
  source : String,
  gobbling~ : SpaceGobbling = SpaceGobbling::Lines,
) -> @ast.Template raise @value.VtlError {
  let chars = source.to_array()
  let p : Parser = {
    chars,
    len: chars.length(),
    idx: 0,
    line: 1,
    col: 1,
    gobbling,
  }
  let nodes = p.parse_block(TopLevel)
  @ast.Template::new(nodes)
}

///|
/// Parse a standalone VTL expression string (used by tests and string interpolation).
pub fn parse_expr_str(source : String) -> @ast.Expr raise @value.VtlError {
  let chars = source.to_array()
  let p : Parser = {
    chars,
    len: chars.length(),
    idx: 0,
    line: 1,
    col: 1,
    gobbling: SpaceGobbling::None,
  }
  p.skip_expr_ws()
  let expr = p.parse_expr()
  p.skip_expr_ws()
  if !p.eof() {
    raise @value.ParseError(p.pos(), "unexpected trailing token in expression")
  }
  expr
}

///|
priv enum BlockStop {
  TopLevel
  EndOnly(String) // e.g. "#foreach", "#macro", "#define", "#@block"
  IfBranch // stops on #elseif, #else, #end
  ForeachBody // stops on #else, #end
}

///|
fn Parser::pos(self : Parser) -> @value.Pos {
  @value.Pos::new(self.line, self.col)
}

///|
fn Parser::eof(self : Parser) -> Bool {
  self.idx >= self.len
}

///|
fn Parser::peek(self : Parser) -> Char? {
  if self.idx < self.len {
    Some(self.chars[self.idx])
  } else {
    None
  }
}

///|
fn Parser::peek_at(self : Parser, offset : Int32) -> Char? {
  let j = self.idx + offset
  if j >= 0 && j < self.len {
    Some(self.chars[j])
  } else {
    None
  }
}

///|
fn Parser::advance(self : Parser) -> Char {
  let ch = self.chars[self.idx]
  self.idx = self.idx + 1
  if ch == '\n' {
    self.line = self.line + 1
    self.col = 1
  } else {
    self.col = self.col + 1
  }
  ch
}

///|
fn Parser::slice_str(self : Parser, start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(self.chars[i])
  }
  buf.to_string()
}

///|
fn is_ident_start(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
fn is_ident_cont(ch : Char) -> Bool {
  is_ident_start(ch) || (ch >= '0' && ch <= '9')
}

///|
fn is_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_known_directive(name : String) -> Bool {
  match name {
    "set"
    | "if"
    | "elseif"
    | "else"
    | "end"
    | "foreach"
    | "break"
    | "stop"
    | "include"
    | "parse"
    | "macro"
    | "velocimacro"
    | "define"
    | "evaluate" => true
    _ => false
  }
}

///|
/// Push text into `nodes`, coalescing adjacent `Text` nodes.
fn push_text(nodes : Array[@ast.Node], text : String) -> Unit {
  if text.length() == 0 {
    return
  }
  if !nodes.is_empty() {
    let last = nodes.length() - 1
    match nodes[last] {
      @ast.Text(prev) => {
        nodes[last] = @ast.Text(prev + text)
        return
      }
      _ => ()
    }
  }
  nodes.push(@ast.Text(text))
}

///|
/// Repeat a character `n` times.
fn repeat_char(ch : Char, n : Int32) -> String {
  if n <= 0 {
    return ""
  }
  let buf = StringBuilder()
  for _i = 0; _i < n; _i = _i + 1 {
    buf.write_char(ch)
  }
  buf.to_string()
}

///|
/// Check if the remaining text on the current line (from `self.idx`) consists only
/// of horizontal whitespace followed by `\r\n`, `\n`, or EOF.
fn Parser::rest_of_line_is_blank(self : Parser) -> Bool {
  let mut j = self.idx
  while j < self.len {
    let ch = self.chars[j]
    if is_hspace(ch) {
      j = j + 1
    } else if ch == '\n' || ch == '\r' {
      return true
    } else {
      return false
    }
  }
  true
}

///|
/// Consume trailing horizontal whitespace and at most one newline (`\r\n` or `\n`).
fn Parser::consume_rest_of_line(self : Parser) -> Unit {
  while !self.eof() {
    match self.peek() {
      Some(ch) if is_hspace(ch) => ignore(self.advance())
      Some('\r') => {
        ignore(self.advance())
        if self.peek() == Some('\n') {
          ignore(self.advance())
        }
        return
      }
      Some('\n') => {
        ignore(self.advance())
        return
      }
      _ => return
    }
  }
}

///|
/// Apply `Lines`/`Structured` gobbling for a directive token:
/// if `leading_indent` is `Some(indent)` and the rest of the line is blank,
/// strip the leading horizontal whitespace from `nodes` and consume trailing whitespace + newline.
fn Parser::maybe_gobble_line(
  self : Parser,
  nodes : Array[@ast.Node],
  leading_indent : Int32?,
) -> Unit {
  match self.gobbling {
    SpaceGobbling::None => ()
    SpaceGobbling::Bc =>
      if self.rest_of_line_is_blank() {
        self.consume_rest_of_line()
      }
    SpaceGobbling::Lines | SpaceGobbling::Structured =>
      match leading_indent {
        Some(indent) =>
          if self.rest_of_line_is_blank() {
            strip_trailing_chars(nodes, indent)
            self.consume_rest_of_line()
          }
        None => ()
      }
  }
}

///|
/// Peek whether a valid reference starts at `offset` (where `chars[offset] == '$'`).
fn Parser::starts_valid_ref_at(self : Parser, offset : Int32) -> Bool {
  if offset >= self.len || self.chars[offset] != '$' {
    return false
  }
  let mut j = offset + 1
  if j >= self.len {
    return false
  }
  if self.chars[j] == '!' {
    j = j + 1
    if j >= self.len {
      return false
    }
  }
  if self.chars[j] == '{' {
    j = j + 1
    return j < self.len && is_ident_start(self.chars[j])
  }
  is_ident_start(self.chars[j])
}

///|
/// Peek a directive name starting at `offset` (where `chars[offset] == '#'`).
/// Returns `Some((name, end_offset, is_block_macro, is_formal))` if `#name`, `#{name}`,
/// or `#@name` forms a recognized directive or macro call.
fn Parser::peek_directive_at(
  self : Parser,
  offset : Int32,
) -> (String, Int32, Bool, Bool)? {
  if offset >= self.len || self.chars[offset] != '#' {
    return None
  }
  let mut j = offset + 1
  if j >= self.len {
    return None
  }
  // Comments & literal blocks are not directives
  if self.chars[j] == '#' || self.chars[j] == '*' || self.chars[j] == '[' {
    return None
  }
  let mut is_block_macro = false
  let mut is_formal = false
  if self.chars[j] == '@' {
    is_block_macro = true
    j = j + 1
  }
  if j < self.len && self.chars[j] == '{' {
    is_formal = true
    j = j + 1
  }
  if j >= self.len || !is_ident_start(self.chars[j]) {
    return None
  }
  let name_start = j
  while j < self.len && is_ident_cont(self.chars[j]) {
    j = j + 1
  }
  let name = self.slice_str(name_start, j)
  if is_formal {
    if j >= self.len || self.chars[j] != '}' {
      return None
    }
    j = j + 1
  }
  if is_block_macro {
    return Some((name, j, true, is_formal))
  }
  if is_known_directive(name) {
    return Some((name, j, false, is_formal))
  }
  // User macro call: `#foo(...)` (must be followed by optional hspace + '(')
  let mut k = j
  while k < self.len && is_hspace(self.chars[k]) {
    k = k + 1
  }
  if k < self.len && self.chars[k] == '(' {
    return Some((name, j, false, is_formal))
  }
  None
}

///|
/// Peek a bare zero-arg macro candidate `#name` or `#{name}` (not followed by `(`).
fn Parser::peek_bare_macro_at(
  self : Parser,
  offset : Int32,
) -> (String, Int32, Bool)? {
  if offset >= self.len || self.chars[offset] != '#' {
    return None
  }
  let mut j = offset + 1
  if j >= self.len {
    return None
  }
  let mut is_formal = false
  if self.chars[j] == '{' {
    is_formal = true
    j = j + 1
  }
  if j >= self.len || !is_ident_start(self.chars[j]) {
    return None
  }
  let name_start = j
  while j < self.len && is_ident_cont(self.chars[j]) {
    j = j + 1
  }
  let name = self.slice_str(name_start, j)
  if is_formal {
    if j >= self.len || self.chars[j] != '}' {
      return None
    }
    j = j + 1
  }
  if is_known_directive(name) {
    return None
  }
  Some((name, j, is_formal))
}

///|
/// Parse a sequence of template nodes until `stop` condition or EOF.
fn Parser::parse_block(
  self : Parser,
  stop : BlockStop,
) -> Array[@ast.Node] raise @value.VtlError {
  let nodes : Array[@ast.Node] = []
  let text_buf = StringBuilder()
  let flush_text = fn() {
    let s = text_buf.to_string()
    if s.length() > 0 {
      push_text(nodes, s)
      text_buf.reset()
    }
  }

  while !self.eof() {
    match self.peek() {
      Some('\\') => {
        // Count consecutive backslashes
        let mut bs = 0
        while self.peek_at(bs) == Some('\\') {
          bs = bs + 1
        }
        let after = self.idx + bs
        if self.starts_valid_ref_at(after) {
          flush_text()
          for _i = 0; _i < bs; _i = _i + 1 {
            ignore(self.advance())
          }
          let ref_expr = self.parse_ref()
          nodes.push(@ast.RefNode(ref_expr, bs))
        } else {
          match self.peek_directive_at(after) {
            Some((dname, dend, _is_bm, _is_formal)) =>
              if bs % 2 == 1 {
                // Odd backslashes escape the directive token itself!
                text_buf.write_string(repeat_char('\\', (bs - 1) / 2))
                text_buf.write_string(self.slice_str(after, dend))
                while self.idx < dend {
                  ignore(self.advance())
                }
              } else {
                // Even backslashes emit bs/2 backslashes, then execute directive
                text_buf.write_string(repeat_char('\\', bs / 2))
                for _i = 0; _i < bs; _i = _i + 1 {
                  ignore(self.advance())
                }
                // Check if this directive terminates the current block
                if self.is_stop_directive(stop, dname) {
                  flush_text()
                  return nodes
                }
                flush_text()
                self.parse_directive_into(nodes)
              }
            None =>
              // Backslashes not touching VTL -> schmoo verbatim
              for _i = 0; _i < bs; _i = _i + 1 {
                text_buf.write_char(self.advance())
              }
          }
        }
      }
      Some('$') =>
        if self.starts_valid_ref_at(self.idx) {
          flush_text()
          let ref_expr = self.parse_ref()
          nodes.push(@ast.RefNode(ref_expr, 0))
        } else {
          text_buf.write_char(self.advance())
        }
      Some('#') =>
        if self.peek_at(1) == Some('#') {
          // Single-line comment ## ... \n
          flush_text()
          ignore(self.advance())
          ignore(self.advance())
          while !self.eof() {
            let ch = self.advance()
            if ch == '\n' {
              break
            } else if ch == '\r' {
              if self.peek() == Some('\n') {
                ignore(self.advance())
              }
              break
            }
          }
          nodes.push(@ast.Comment)
        } else if self.peek_at(1) == Some('*') {
          // Multi-line block comment #* ... *# (per Velocity 2.4.1, unclosed #* consumes to EOF)
          flush_text()
          ignore(self.advance())
          ignore(self.advance())
          while !self.eof() {
            if self.peek() == Some('*') && self.peek_at(1) == Some('#') {
              ignore(self.advance())
              ignore(self.advance())
              break
            }
            ignore(self.advance())
          }
          nodes.push(@ast.Comment)
        } else if self.peek_at(1) == Some('[') && self.peek_at(2) == Some('[') {
          // Unparsed literal block #[[ ... ]]#
          flush_text()
          let start_pos = self.pos()
          ignore(self.advance())
          ignore(self.advance())
          ignore(self.advance())
          let lit_buf = StringBuilder()
          let mut closed = false
          while !self.eof() {
            if self.peek() == Some(']') &&
              self.peek_at(1) == Some(']') &&
              self.peek_at(2) == Some('#') {
              ignore(self.advance())
              ignore(self.advance())
              ignore(self.advance())
              closed = true
              break
            }
            lit_buf.write_char(self.advance())
          }
          if !closed {
            raise @value.LexError(
              start_pos, "unclosed unparsed literal block #[[ ... ]]#",
            )
          }
          nodes.push(@ast.LiteralBlock(lit_buf.to_string()))
        } else {
          match self.peek_directive_at(self.idx) {
            Some((dname, _dend, _is_bm, _is_formal)) => {
              if self.is_stop_directive(stop, dname) {
                flush_text()
                return nodes
              }
              flush_text()
              self.parse_directive_into(nodes)
            }
            None =>
              match self.peek_bare_macro_at(self.idx) {
                Some((mname, end_idx, is_formal)) => {
                  flush_text()
                  while self.idx < end_idx {
                    ignore(self.advance())
                  }
                  let tag = if is_formal { -2 } else { -1 }
                  nodes.push(@ast.MacroCallDirective(mname, [], None, tag))
                }
                None => text_buf.write_char(self.advance())
              }
          }
        }
      Some(_) => text_buf.write_char(self.advance())
      None => break
    }
  }
  flush_text()
  match stop {
    TopLevel => nodes
    EndOnly(kind) =>
      raise @value.ParseError(
        self.pos(),
        "unclosed \{kind} directive (missing #end)",
      )
    IfBranch =>
      raise @value.ParseError(
        self.pos(),
        "unclosed #if directive (missing #end)",
      )
    ForeachBody =>
      raise @value.ParseError(
        self.pos(),
        "unclosed #foreach directive (missing #end)",
      )
  }
}

///|
fn Parser::is_stop_directive(
  self : Parser,
  stop : BlockStop,
  dname : String,
) -> Bool {
  ignore(self)
  match stop {
    TopLevel => false
    EndOnly(_) => dname == "end"
    IfBranch => dname == "elseif" || dname == "else" || dname == "end"
    ForeachBody => dname == "else" || dname == "end"
  }
}

///|
/// Consume the directive header (`#name`, `#{name}`, or `#@name`) at `self.idx`.
fn Parser::consume_directive_header(self : Parser) -> (String, Bool) {
  ignore(self.advance()) // '#'
  let mut is_block = false
  if self.peek() == Some('@') {
    is_block = true
    ignore(self.advance())
  }
  let mut formal = false
  if self.peek() == Some('{') {
    formal = true
    ignore(self.advance())
  }
  let start = self.idx
  while !self.eof() {
    match self.peek() {
      Some(ch) if is_ident_cont(ch) => ignore(self.advance())
      _ => break
    }
  }
  let name = self.slice_str(start, self.idx)
  if formal && self.peek() == Some('}') {
    ignore(self.advance())
  }
  (name, is_block)
}

///|
/// Parse a single directive at `self.idx` and push the resulting AST node into `nodes`.
fn Parser::parse_directive_into(
  self : Parser,
  nodes : Array[@ast.Node],
) -> Unit raise @value.VtlError {
  let start_pos = self.pos()
  let leading = trailing_line_indent(nodes)
  let leading_str = trailing_line_indent_str(nodes)
  let (name, is_block_macro) = self.consume_directive_header()

  if is_block_macro {
    let args = self.parse_macro_call_args()
    self.maybe_gobble_line(nodes, leading)
    let body = self.parse_block(EndOnly("#@\{name}"))
    let end_leading = trailing_line_indent(body)
    ignore(self.consume_directive_header()) // #end
    self.maybe_gobble_line(body, end_leading)
    if self.gobbling == SpaceGobbling::Structured {
      match leading_str {
        Some(dir_ind) => dedent_structured_body(body, dir_ind)
        None => ()
      }
    }
    nodes.push(@ast.MacroCallDirective(name, args, Some(body), 0))
    return
  }

  match name {
    "set" => {
      self.skip_hspace()
      self.expect_char('(', "#set requires '('")
      self.skip_expr_ws()
      let lval = self.parse_lvalue()
      self.skip_expr_ws()
      self.expect_char('=', "#set requires '='")
      self.skip_expr_ws()
      let rhs = self.parse_expr()
      self.skip_expr_ws()
      self.expect_char(')', "unclosed #set(...)")
      self.maybe_gobble_line(nodes, leading)
      nodes.push(@ast.SetDirective(lval, rhs))
    }
    "if" => {
      self.skip_hspace()
      self.expect_char('(', "#if requires '('")
      self.skip_expr_ws()
      let cond = self.parse_expr()
      self.skip_expr_ws()
      self.expect_char(')', "unclosed #if(...)")
      self.maybe_gobble_line(nodes, leading)
      let branches : Array[(@ast.Expr, Array[@ast.Node])] = []
      let first_body = self.parse_block(IfBranch)
      branches.push((cond, first_body))
      let mut else_body : Array[@ast.Node]? = None
      let mut prev_body = first_body
      while true {
        let branch_leading = trailing_line_indent(prev_body)
        let (next_name, _) = self.consume_directive_header()
        if next_name == "elseif" {
          self.skip_hspace()
          self.expect_char('(', "#elseif requires '('")
          self.skip_expr_ws()
          let econd = self.parse_expr()
          self.skip_expr_ws()
          self.expect_char(')', "unclosed #elseif(...)")
          self.maybe_gobble_line(prev_body, branch_leading)
          let ebody = self.parse_block(IfBranch)
          branches.push((econd, ebody))
          prev_body = ebody
        } else if next_name == "else" {
          self.maybe_gobble_line(prev_body, branch_leading)
          let eb = self.parse_block(EndOnly("#if/#else"))
          let end_leading = trailing_line_indent(eb)
          ignore(self.consume_directive_header()) // #end
          self.maybe_gobble_line(eb, end_leading)
          else_body = Some(eb)
          break
        } else if next_name == "end" {
          if branch_leading is Some(_) {
            self.maybe_gobble_line(prev_body, branch_leading)
          } else {
            self.maybe_gobble_line(nodes, leading)
          }
          break
        } else {
          raise @value.ParseError(
            self.pos(),
            "unexpected #\{next_name} inside #if",
          )
        }
      }
      if self.gobbling == SpaceGobbling::Structured {
        match leading_str {
          Some(dir_ind) => {
            for br in branches {
              dedent_structured_body(br.1, dir_ind)
            }
            match else_body {
              Some(eb) => dedent_structured_body(eb, dir_ind)
              None => ()
            }
          }
          None => ()
        }
      }
      nodes.push(@ast.IfDirective(branches, else_body))
    }
    "foreach" => {
      self.skip_hspace()
      self.expect_char('(', "#foreach requires '('")
      self.skip_expr_ws()
      self.expect_char('$', "#foreach loop variable must start with '$'")
      let var_formal = self.peek() == Some('{')
      if var_formal {
        ignore(self.advance())
      }
      let var_name = self.parse_ident()
      if var_formal {
        self.expect_char('}', "unclosed '${...}' in #foreach variable")
      }
      self.skip_expr_ws()
      let kw = self.parse_ident()
      if kw != "in" {
        raise @value.ParseError(self.pos(), "expected 'in' in #foreach")
      }
      self.skip_expr_ws()
      let iter_expr = self.parse_expr()
      self.skip_expr_ws()
      self.expect_char(')', "unclosed #foreach(...)")
      self.maybe_gobble_line(nodes, leading)
      let body = self.parse_block(ForeachBody)
      let body_leading = trailing_line_indent(body)
      let (next_name, _) = self.consume_directive_header()
      let mut else_body : Array[@ast.Node]? = None
      if next_name == "else" {
        self.maybe_gobble_line(body, body_leading)
        let eb = self.parse_block(EndOnly("#foreach/#else"))
        let end_leading = trailing_line_indent(eb)
        ignore(self.consume_directive_header()) // #end
        self.maybe_gobble_line(eb, end_leading)
        else_body = Some(eb)
      } else if next_name == "end" {
        if body_leading is Some(_) {
          self.maybe_gobble_line(body, body_leading)
        } else {
          self.maybe_gobble_line(nodes, leading)
        }
      } else {
        raise @value.ParseError(
          self.pos(),
          "unexpected #\{next_name} inside #foreach",
        )
      }
      if self.gobbling == SpaceGobbling::Structured {
        match leading_str {
          Some(dir_ind) => {
            dedent_structured_body(body, dir_ind)
            match else_body {
              Some(eb) => dedent_structured_body(eb, dir_ind)
              None => ()
            }
          }
          None => ()
        }
      }
      nodes.push(@ast.ForeachDirective(var_name, iter_expr, body, else_body))
    }
    "break" => {
      let mut scope_expr : @ast.Expr? = None
      let saved_idx = self.idx
      let saved_line = self.line
      let saved_col = self.col
      self.skip_hspace()
      if self.peek() == Some('(') {
        ignore(self.advance())
        self.skip_expr_ws()
        if self.peek() == Some(')') {
          ignore(self.advance())
        } else {
          scope_expr = Some(self.parse_expr())
          self.skip_expr_ws()
          self.expect_char(')', "unclosed #break(...)")
        }
      } else {
        self.idx = saved_idx
        self.line = saved_line
        self.col = saved_col
      }
      self.maybe_gobble_line(nodes, leading)
      nodes.push(@ast.BreakDirective(scope_expr))
    }
    "stop" => {
      self.maybe_gobble_line(nodes, leading)
      nodes.push(@ast.StopDirective)
    }
    "include" => {
      let args = self.parse_macro_call_args()
      if self.gobbling == SpaceGobbling::Lines ||
        self.gobbling == SpaceGobbling::Structured {
        self.maybe_gobble_line(nodes, leading)
      }
      nodes.push(@ast.IncludeDirective(args))
    }
    "parse" => {
      self.skip_hspace()
      self.expect_char('(', "#parse requires '('")
      self.skip_expr_ws()
      let target = self.parse_expr()
      self.skip_expr_ws()
      self.expect_char(')', "unclosed #parse(...)")
      if self.gobbling == SpaceGobbling::Lines ||
        self.gobbling == SpaceGobbling::Structured {
        self.maybe_gobble_line(nodes, leading)
      }
      nodes.push(@ast.ParseDirective(target))
    }
    "evaluate" => {
      self.skip_hspace()
      self.expect_char('(', "#evaluate requires '('")
      self.skip_expr_ws()
      let expr = self.parse_expr()
      self.skip_expr_ws()
      self.expect_char(')', "unclosed #evaluate(...)")
      nodes.push(@ast.EvaluateDirective(expr))
    }
    "macro" | "velocimacro" => {
      self.skip_hspace()
      self.expect_char('(', "#macro requires '('")
      self.skip_expr_ws()
      let mname = self.parse_ident()
      let params : Array[@ast.MacroParam] = []
      while true {
        self.skip_expr_ws()
        if self.peek() == Some(',') {
          ignore(self.advance())
          self.skip_expr_ws()
        }
        if self.peek() == Some(')') {
          ignore(self.advance())
          break
        }
        if self.peek() != Some('$') {
          raise @value.ParseError(
            self.pos(),
            "expected '$param' or ')' in #macro parameter list",
          )
        }
        ignore(self.advance())
        let pname = self.parse_ident()
        self.skip_expr_ws()
        let default_val = if self.peek() == Some('=') {
          ignore(self.advance())
          self.skip_expr_ws()
          Some(self.parse_expr())
        } else {
          None
        }
        params.push({ name: pname, default_val, })
      }
      self.maybe_gobble_line(nodes, leading)
      let body = self.parse_block(EndOnly("#macro"))
      let end_leading = trailing_line_indent(body)
      ignore(self.consume_directive_header()) // #end
      if end_leading is Some(_) {
        self.maybe_gobble_line(body, end_leading)
      } else {
        self.maybe_gobble_line(nodes, leading)
      }
      if self.gobbling == SpaceGobbling::Structured {
        match leading_str {
          Some(dir_ind) => dedent_structured_body(body, dir_ind)
          None => ()
        }
      }
      nodes.push(@ast.MacroDefDirective(mname, params, body))
    }
    "define" => {
      self.skip_hspace()
      self.expect_char('(', "#define requires '('")
      self.skip_expr_ws()
      self.expect_char('$', "#define target must start with '$'")
      let def_formal = self.peek() == Some('{')
      if def_formal {
        ignore(self.advance())
      }
      let dname = self.parse_ident()
      if def_formal {
        self.expect_char('}', "unclosed '${...}' in #define target")
      }
      self.skip_expr_ws()
      self.expect_char(')', "unclosed #define(...)")
      self.maybe_gobble_line(nodes, leading)
      let body = self.parse_block(EndOnly("#define"))
      let end_leading = trailing_line_indent(body)
      ignore(self.consume_directive_header()) // #end
      if end_leading is Some(_) {
        self.maybe_gobble_line(body, end_leading)
      } else {
        self.maybe_gobble_line(nodes, leading)
      }
      if self.gobbling == SpaceGobbling::Structured {
        match leading_str {
          Some(dir_ind) => dedent_structured_body(body, dir_ind)
          None => ()
        }
      }
      nodes.push(@ast.DefineDirective(dname, body))
    }
    "end" | "else" | "elseif" =>
      raise @value.ParseError(
        start_pos,
        "unexpected #\{name} without matching opening directive",
      )
    _ => {
      // User-defined macro invocation `#name(args...)`
      let args = self.parse_macro_call_args()
      self.maybe_gobble_line(nodes, leading)
      nodes.push(@ast.MacroCallDirective(name, args, None, 0))
    }
  }
}

///|
fn Parser::skip_hspace(self : Parser) -> Unit {
  while !self.eof() {
    match self.peek() {
      Some(ch) if is_hspace(ch) => ignore(self.advance())
      _ => break
    }
  }
}

///|
fn Parser::skip_expr_ws(self : Parser) -> Unit {
  while !self.eof() {
    match self.peek() {
      Some(' ') | Some('\t') | Some('\n') | Some('\r') => ignore(self.advance())
      _ => break
    }
  }
}

///|
fn Parser::expect_char(
  self : Parser,
  expected : Char,
  msg : String,
) -> Unit raise @value.VtlError {
  if self.peek() != Some(expected) {
    raise @value.ParseError(self.pos(), msg)
  }
  ignore(self.advance())
}

///|
fn Parser::parse_ident(self : Parser) -> String raise @value.VtlError {
  let start = self.idx
  match self.peek() {
    Some(ch) if is_ident_start(ch) => ignore(self.advance())
    _ => raise @value.ParseError(self.pos(), "expected identifier")
  }
  while !self.eof() {
    match self.peek() {
      Some(ch) if is_ident_cont(ch) => ignore(self.advance())
      _ => break
    }
  }
  self.slice_str(start, self.idx)
}

///|
/// Parse `(` arg1, arg2, ... `)` or space-separated macro call args `(` arg1 arg2 `)`.
fn Parser::parse_macro_call_args(
  self : Parser,
) -> Array[@ast.Expr] raise @value.VtlError {
  self.skip_hspace()
  self.expect_char('(', "expected '(' for macro call")
  let args : Array[@ast.Expr] = []
  self.skip_expr_ws()
  if self.peek() == Some(')') {
    ignore(self.advance())
    return args
  }
  while true {
    self.skip_expr_ws()
    if self.peek() == Some(')') {
      ignore(self.advance())
      break
    }
    args.push(self.parse_expr())
    self.skip_expr_ws()
    if self.peek() == Some(',') {
      ignore(self.advance())
    } else if self.peek() == Some(')') {
      ignore(self.advance())
      break
    }
  }
  args
}

///|
fn Parser::parse_paren_expr_list(
  self : Parser,
  ctx_name : String,
) -> Array[@ast.Expr] raise @value.VtlError {
  self.skip_hspace()
  self.expect_char('(', "\{ctx_name} requires '('")
  let args : Array[@ast.Expr] = []
  self.skip_expr_ws()
  if self.peek() == Some(')') {
    ignore(self.advance())
    return args
  }
  while true {
    self.skip_expr_ws()
    args.push(self.parse_expr())
    self.skip_expr_ws()
    if self.peek() == Some(',') {
      ignore(self.advance())
    } else if self.peek() == Some(')') {
      ignore(self.advance())
      break
    } else {
      raise @value.ParseError(self.pos(), "expected ',' or ')' in \{ctx_name}")
    }
  }
  args
}

///|
/// Parse a VTL reference starting at `$`:
/// `$foo`, `${foo}`, `$!foo`, `$!{foo}`, `$foo.bar(1)[0]`.
fn Parser::parse_ref(self : Parser) -> @ast.RefExpr raise @value.VtlError {
  let start_idx = self.idx
  let start_pos = self.pos()
  self.expect_char('$', "expected '$' at start of reference")
  let mut silent = false
  let mut formal = false
  if self.peek() == Some('!') {
    silent = true
    ignore(self.advance())
  }
  if self.peek() == Some('{') {
    formal = true
    ignore(self.advance())
  }
  let root = self.parse_ident()
  let segments : Array[@ast.RefSegment] = []
  while !self.eof() {
    if self.peek() == Some('.') {
      // Only consume '.' if followed by an identifier start
      match self.peek_at(1) {
        Some(ch) if is_ident_start(ch) => {
          ignore(self.advance()) // '.'
          let prop_name = self.parse_ident()
          if self.peek() == Some('(') {
            let args = self.parse_paren_expr_list(".\{prop_name}")
            segments.push(@ast.Method(prop_name, args))
          } else {
            segments.push(@ast.Prop(prop_name))
          }
        }
        _ => break
      }
    } else if self.peek() == Some('[') {
      ignore(self.advance()) // '['
      self.skip_expr_ws()
      let idx_expr = self.parse_expr()
      self.skip_expr_ws()
      self.expect_char(']', "unclosed index '[...]' in reference")
      segments.push(@ast.Index(idx_expr))
    } else {
      break
    }
  }
  let mut alternate : @ast.Expr? = None
  if formal {
    if self.peek() == Some('|') {
      ignore(self.advance())
      self.skip_expr_ws()
      alternate = Some(self.parse_expr())
      self.skip_expr_ws()
    }
    self.expect_char('}', "unclosed formal reference '${...}'")
  }
  let raw = self.slice_str(start_idx, self.idx)
  { silent, formal, raw, root, segments, alternate, pos: start_pos, }
}

///|
/// Parse an assignment target `$x`, `$a.b`, `$a[i]` for `#set(...)`.
fn Parser::parse_lvalue(self : Parser) -> @ast.LValue raise @value.VtlError {
  let ref_expr = self.parse_ref()
  if ref_expr.silent {
    raise @value.ParseError(
      ref_expr.pos,
      "#set target cannot be a silent reference",
    )
  }
  { root: ref_expr.root, segments: ref_expr.segments, pos: ref_expr.pos, }
}

///|
/// Expression grammar with standard VTL precedence:
///   or -> and -> equality -> relational -> additive -> multiplicative -> unary -> primary
fn Parser::parse_expr(self : Parser) -> @ast.Expr raise @value.VtlError {
  self.parse_or()
}

///|
fn Parser::match_word_op(self : Parser, word : String) -> Bool {
  let wchars = word.to_array()
  let wlen = wchars.length()
  if self.idx + wlen > self.len {
    return false
  }
  for i = 0; i < wlen; i = i + 1 {
    if self.chars[self.idx + i] != wchars[i] {
      return false
    }
  }
  // Word operator must not be followed by an identifier character
  if self.idx + wlen < self.len && is_ident_cont(self.chars[self.idx + wlen]) {
    return false
  }
  for _i = 0; _i < wlen; _i = _i + 1 {
    ignore(self.advance())
  }
  true
}

///|
fn Parser::parse_or(self : Parser) -> @ast.Expr raise @value.VtlError {
  let mut left = self.parse_and()
  while true {
    self.skip_expr_ws()
    if self.peek() == Some('|') && self.peek_at(1) == Some('|') {
      ignore(self.advance())
      ignore(self.advance())
      self.skip_expr_ws()
      let right = self.parse_and()
      left = @ast.Binary(@ast.Or, left, right)
    } else if self.match_word_op("or") {
      self.skip_expr_ws()
      let right = self.parse_and()
      left = @ast.Binary(@ast.Or, left, right)
    } else {
      break
    }
  }
  left
}

///|
fn Parser::parse_and(self : Parser) -> @ast.Expr raise @value.VtlError {
  let mut left = self.parse_equality()
  while true {
    self.skip_expr_ws()
    if self.peek() == Some('&') && self.peek_at(1) == Some('&') {
      ignore(self.advance())
      ignore(self.advance())
      self.skip_expr_ws()
      let right = self.parse_equality()
      left = @ast.Binary(@ast.And, left, right)
    } else if self.match_word_op("and") {
      self.skip_expr_ws()
      let right = self.parse_equality()
      left = @ast.Binary(@ast.And, left, right)
    } else {
      break
    }
  }
  left
}

///|
fn Parser::parse_equality(self : Parser) -> @ast.Expr raise @value.VtlError {
  let mut left = self.parse_relational()
  while true {
    self.skip_expr_ws()
    if self.peek() == Some('=') && self.peek_at(1) == Some('=') {
      ignore(self.advance())
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Eq, left, self.parse_relational())
    } else if self.peek() == Some('!') && self.peek_at(1) == Some('=') {
      ignore(self.advance())
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Ne, left, self.parse_relational())
    } else if self.match_word_op("eq") {
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Eq, left, self.parse_relational())
    } else if self.match_word_op("ne") {
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Ne, left, self.parse_relational())
    } else {
      break
    }
  }
  left
}

///|
fn Parser::parse_relational(self : Parser) -> @ast.Expr raise @value.VtlError {
  let mut left = self.parse_additive()
  while true {
    self.skip_expr_ws()
    if self.peek() == Some('<') && self.peek_at(1) == Some('=') {
      ignore(self.advance())
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Le, left, self.parse_additive())
    } else if self.peek() == Some('>') && self.peek_at(1) == Some('=') {
      ignore(self.advance())
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Ge, left, self.parse_additive())
    } else if self.peek() == Some('<') {
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Lt, left, self.parse_additive())
    } else if self.peek() == Some('>') {
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Gt, left, self.parse_additive())
    } else if self.match_word_op("le") {
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Le, left, self.parse_additive())
    } else if self.match_word_op("ge") {
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Ge, left, self.parse_additive())
    } else if self.match_word_op("lt") {
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Lt, left, self.parse_additive())
    } else if self.match_word_op("gt") {
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Gt, left, self.parse_additive())
    } else {
      break
    }
  }
  left
}

///|
fn Parser::parse_additive(self : Parser) -> @ast.Expr raise @value.VtlError {
  let mut left = self.parse_multiplicative()
  while true {
    self.skip_expr_ws()
    if self.peek() == Some('+') {
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Add, left, self.parse_multiplicative())
    } else if self.peek() == Some('-') {
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Sub, left, self.parse_multiplicative())
    } else {
      break
    }
  }
  left
}

///|
fn Parser::parse_multiplicative(
  self : Parser,
) -> @ast.Expr raise @value.VtlError {
  let mut left = self.parse_unary()
  while true {
    self.skip_expr_ws()
    if self.peek() == Some('*') {
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Mul, left, self.parse_unary())
    } else if self.peek() == Some('/') {
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Div, left, self.parse_unary())
    } else if self.peek() == Some('%') {
      ignore(self.advance())
      self.skip_expr_ws()
      left = @ast.Binary(@ast.Mod, left, self.parse_unary())
    } else {
      break
    }
  }
  left
}

///|
fn Parser::parse_unary(self : Parser) -> @ast.Expr raise @value.VtlError {
  self.skip_expr_ws()
  if self.peek() == Some('!') {
    ignore(self.advance())
    self.skip_expr_ws()
    return @ast.Unary(@ast.Not, self.parse_unary())
  }
  if self.match_word_op("not") {
    self.skip_expr_ws()
    return @ast.Unary(@ast.Not, self.parse_unary())
  }
  if self.peek() == Some('-') {
    ignore(self.advance())
    self.skip_expr_ws()
    return @ast.Unary(@ast.Neg, self.parse_unary())
  }
  self.parse_primary()
}

///|
fn Parser::parse_primary(self : Parser) -> @ast.Expr raise @value.VtlError {
  self.skip_expr_ws()
  let start_pos = self.pos()
  match self.peek() {
    Some('(') => {
      ignore(self.advance())
      self.skip_expr_ws()
      let inner = self.parse_expr()
      self.skip_expr_ws()
      self.expect_char(')', "unclosed '(' in expression")
      inner
    }
    Some('$') => @ast.Ref(self.parse_ref())
    Some('"') => self.parse_string_lit('"', true)
    Some('\'') => self.parse_string_lit('\'', false)
    Some('[') => self.parse_list_or_range()
    Some('{') => self.parse_map_lit()
    Some(ch) if is_digit(ch) => self.parse_number_lit()
    Some(ch) if is_ident_start(ch) => {
      let word = self.parse_ident()
      match word {
        "true" => @ast.BoolLit(true)
        "false" => @ast.BoolLit(false)
        "null" => @ast.NullLit
        _ =>
          raise @value.ParseError(
            start_pos,
            "unexpected bare identifier '\{word}' in expression",
          )
      }
    }
    _ => raise @value.ParseError(start_pos, "unexpected token in expression")
  }
}

///|
/// Parse a double-quoted (interpolated) or single-quoted (literal) VTL string.
/// Velocity supports doubled quotes (`""` inside `"..."` and `''` inside `'...'`).
fn Parser::parse_string_lit(
  self : Parser,
  quote : Char,
  interpolated : Bool,
) -> @ast.Expr raise @value.VtlError {
  let start_pos = self.pos()
  ignore(self.advance()) // opening quote
  let buf = StringBuilder()
  while !self.eof() {
    let ch = self.advance()
    if ch == quote {
      // Doubled quote escape (`""` or `''`)
      if self.peek() == Some(quote) {
        ignore(self.advance())
        buf.write_char(quote)
      } else {
        return @ast.StrLit(buf.to_string(), interpolated)
      }
    } else {
      buf.write_char(ch)
    }
  }
  raise @value.LexError(start_pos, "unclosed string literal")
}

///|
/// Parse an integer or floating-point number literal.
fn Parser::parse_number_lit(self : Parser) -> @ast.Expr {
  let start = self.idx
  while !self.eof() {
    match self.peek() {
      Some(ch) if is_digit(ch) => ignore(self.advance())
      _ => break
    }
  }
  // Check for decimal point (NOT `..` range operator!)
  let mut is_float = false
  if self.peek() == Some('.') &&
    self.peek_at(1) != Some('.') &&
    (match self.peek_at(1) {
      Some(c) => is_digit(c)
      None => false
    }) {
    is_float = true
    ignore(self.advance()) // '.'
    while !self.eof() {
      match self.peek() {
        Some(ch) if is_digit(ch) => ignore(self.advance())
        _ => break
      }
    }
  }
  // Optional scientific notation exponent: [eE][+-]?[0-9]+
  if self.peek() == Some('e') || self.peek() == Some('E') {
    let mut look = 1
    if self.peek_at(look) == Some('+') || self.peek_at(look) == Some('-') {
      look = look + 1
    }
    let has_exp_digit = match self.peek_at(look) {
      Some(c) => is_digit(c)
      None => false
    }
    if has_exp_digit {
      is_float = true
      ignore(self.advance()) // 'e' or 'E'
      if self.peek() == Some('-') || self.peek() == Some('+') {
        ignore(self.advance())
      }
      while !self.eof() {
        match self.peek() {
          Some(ch) if is_digit(ch) => ignore(self.advance())
          _ => break
        }
      }
    }
  }
  if is_float {
    let raw = self.slice_str(start, self.idx)
    let val = @string.parse_double(raw) catch { _ => 0.0 }
    @ast.FloatLit(val)
  } else {
    let mut acc : Int64 = 0L
    for i = start; i < self.idx; i = i + 1 {
      let d = (self.chars[i].to_int() - '0'.to_int()).to_int64()
      acc = acc * 10L + d
    }
    @ast.IntLit(acc)
  }
}

///|
/// Parse `[a..b]` range literal or `[a, b, c]` list literal.
fn Parser::parse_list_or_range(
  self : Parser,
) -> @ast.Expr raise @value.VtlError {
  ignore(self.advance()) // '['
  self.skip_expr_ws()
  if self.peek() == Some(']') {
    ignore(self.advance())
    return @ast.ListLit([])
  }
  let first = self.parse_expr()
  self.skip_expr_ws()
  if self.peek() == Some('.') && self.peek_at(1) == Some('.') {
    ignore(self.advance())
    ignore(self.advance())
    self.skip_expr_ws()
    let second = self.parse_expr()
    self.skip_expr_ws()
    self.expect_char(']', "unclosed range literal '[a..b]'")
    return @ast.RangeLit(first, second)
  }
  let items : Array[@ast.Expr] = [first]
  while true {
    self.skip_expr_ws()
    if self.peek() == Some(',') {
      ignore(self.advance())
      self.skip_expr_ws()
      items.push(self.parse_expr())
    } else if self.peek() == Some(']') {
      ignore(self.advance())
      return @ast.ListLit(items)
    } else {
      raise @value.ParseError(self.pos(), "expected ',' or ']' in list literal")
    }
  }
  @ast.ListLit(items)
}

///|
/// Parse `{ "k1": v1, "k2": v2 }` map literal.
fn Parser::parse_map_lit(self : Parser) -> @ast.Expr raise @value.VtlError {
  ignore(self.advance()) // '{'
  self.skip_expr_ws()
  let entries : Array[(@ast.Expr, @ast.Expr)] = []
  if self.peek() == Some('}') {
    ignore(self.advance())
    return @ast.MapLit(entries)
  }
  while true {
    self.skip_expr_ws()
    let k = self.parse_expr()
    self.skip_expr_ws()
    self.expect_char(':', "expected ':' in map literal")
    self.skip_expr_ws()
    let v = self.parse_expr()
    entries.push((k, v))
    self.skip_expr_ws()
    if self.peek() == Some(',') {
      ignore(self.advance())
    } else if self.peek() == Some('}') {
      ignore(self.advance())
      break
    } else {
      raise @value.ParseError(self.pos(), "expected ',' or '}' in map literal")
    }
  }
  @ast.MapLit(entries)
}
