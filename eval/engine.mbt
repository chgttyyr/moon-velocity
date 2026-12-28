///|
/// Stored macro definition registered by `#macro` / `#velocimacro`.
priv struct MacroDef {
  params : Array[@ast.MacroParam]
  body : Array[@ast.Node]
}

///|
/// Control-flow signal returned by statement execution.
priv enum Flow {
  Normal
  Break(Int32?)
  Stop
}

///|
/// Apache Velocity Template Language (VTL) Engine.
pub struct Engine {
  priv config : EngineConfig
  priv global_macros : Map[String, MacroDef]
}

///|
/// Create a new VTL `Engine` with the given `config` (defaults to `EngineConfig::default()`).
pub fn Engine::new(config~ : EngineConfig = EngineConfig::default()) -> Engine {
  { config, global_macros: Map([]), }
}

///|
/// Return the engine configuration.
pub fn Engine::config(self : Engine) -> EngineConfig {
  self.config
}

///|
/// Compile a VTL template string into a reusable `@ast.Template`.
pub fn Engine::compile(
  self : Engine,
  source : String,
) -> @ast.Template raise @value.VtlError {
  @parser.parse(source, gobbling=self.config.space_gobbling)
}

///|
/// Register a reusable global macro by compiling a `#macro(...) ... #end` snippet.
pub fn Engine::register_macro_template(
  self : Engine,
  source : String,
) -> Unit raise @value.VtlError {
  let tpl = self.compile(source)
  for node in tpl.nodes {
    match node {
      @ast.MacroDefDirective(name, params, body) =>
        self.global_macros[name] = { params, body, }
      _ => ()
    }
  }
}

///|
/// Parse and render a VTL template string with `ctx` and an optional `loader`
/// for `#include` / `#parse`.
pub fn Engine::render(
  self : Engine,
  source : String,
  ctx : @value.Context,
  loader? : TemplateLoader,
) -> String raise @value.VtlError {
  let tpl = self.compile(source)
  self.render_template(tpl, ctx, loader?)
}

///|
/// Recursively hoist `#macro` / `#velocimacro` definitions across the template AST
/// (including macros nested inside `#if` / `#foreach` blocks, matching Velocity 2.4.1).
fn hoist_macros(
  nodes : Array[@ast.Node],
  macros : Map[String, MacroDef],
) -> Unit {
  for node in nodes {
    match node {
      @ast.MacroDefDirective(name, params, body) =>
        macros[name] = { params, body, }
      @ast.IfDirective(branches, else_body) => {
        for br in branches {
          hoist_macros(br.1, macros)
        }
        match else_body {
          Some(eb) => hoist_macros(eb, macros)
          None => ()
        }
      }
      @ast.ForeachDirective(_, _, body, else_body) => {
        hoist_macros(body, macros)
        match else_body {
          Some(eb) => hoist_macros(eb, macros)
          None => ()
        }
      }
      _ => ()
    }
  }
}

///|
/// Render a pre-compiled `@ast.Template` with `ctx` and an optional `loader`.
pub fn Engine::render_template(
  self : Engine,
  tpl : @ast.Template,
  ctx : @value.Context,
  loader? : TemplateLoader,
) -> String raise @value.VtlError {
  let macros : Map[String, MacroDef] = Map([])
  for entry in self.global_macros {
    macros[entry.0] = entry.1
  }
  hoist_macros(tpl.nodes, macros)
  let state : EvalState = {
    config: self.config,
    ctx,
    loader,
    macros,
    foreach_stack: [],
    next_scope_id: 1,
    stopped: false,
    parse_depth: 0,
    macro_depth: 0,
    eval_depth: 0,
  }
  let out = StringBuilder()
  ignore(state.eval_nodes(tpl.nodes, out))
  out.to_string()
}

///|
priv struct EvalState {
  config : EngineConfig
  ctx : @value.Context
  loader : TemplateLoader?
  macros : Map[String, MacroDef]
  foreach_stack : Array[ForeachMeta]
  mut next_scope_id : Int32
  mut stopped : Bool
  mut parse_depth : Int32
  mut macro_depth : Int32
  mut eval_depth : Int32
}

///|
fn repeat_bs(n : Int32) -> String {
  if n <= 0 {
    return ""
  }
  let buf = StringBuilder()
  for _i = 0; _i < n; _i = _i + 1 {
    buf.write_char('\\')
  }
  buf.to_string()
}

///|
fn EvalState::eval_nodes(
  self : EvalState,
  nodes : Array[@ast.Node],
  out : StringBuilder,
) -> Flow raise @value.VtlError {
  for node in nodes {
    if self.stopped {
      return Stop
    }
    let flow = self.eval_node(node, out)
    if self.stopped {
      return Stop
    }
    match flow {
      Normal => ()
      Break(_) | Stop => return flow
    }
  }
  Normal
}

///|
fn EvalState::eval_node(
  self : EvalState,
  node : @ast.Node,
  out : StringBuilder,
) -> Flow raise @value.VtlError {
  match node {
    @ast.Text(s) | @ast.LiteralBlock(s) => {
      out.write_string(s)
      Normal
    }
    @ast.Comment => Normal
    @ast.RefNode(ref_expr, bs) => {
      self.render_ref(ref_expr, bs, out)
      Normal
    }
    @ast.SetDirective(lval, rhs_expr) => {
      let val = self.eval_expr(rhs_expr)
      self.assign_lvalue(lval, val)
      Normal
    }
    @ast.IfDirective(branches, else_body) => {
      for branch in branches {
        let cond_val = self.eval_expr(branch.0)
        if cond_val.is_truthy() {
          return self.eval_nodes(branch.1, out)
        }
      }
      match else_body {
        Some(eb) => self.eval_nodes(eb, out)
        None => Normal
      }
    }
    @ast.ForeachDirective(var_name, iter_expr, body, else_body) =>
      self.eval_foreach(var_name, iter_expr, body, else_body, out)
    @ast.BreakDirective(scope_opt) =>
      match scope_opt {
        None => Break(None)
        Some(scope_expr) => {
          let sv = self.eval_expr(scope_expr)
          let target_id = match sv.call_method("__scope_id", []) {
            Some(@value.Int(id)) => Some(id.to_int())
            _ => None
          }
          Break(target_id)
        }
      }
    @ast.StopDirective => {
      self.stopped = true
      Stop
    }
    @ast.IncludeDirective(args) => {
      for arg_expr in args {
        let name = self.eval_expr(arg_expr).to_vtl_string()
        let content = self.load_template(name)
        out.write_string(content)
      }
      Normal
    }
    @ast.ParseDirective(target_expr) => {
      let name = self.eval_expr(target_expr).to_vtl_string()
      if self.parse_depth >= self.config.max_parse_depth {
        raise @value.MaxDepthExceeded("#parse", self.config.max_parse_depth)
      }
      let content = self.load_template(name)
      let sub_tpl = @parser.parse(content, gobbling=self.config.space_gobbling)
      hoist_macros(sub_tpl.nodes, self.macros)
      self.parse_depth = self.parse_depth + 1
      let flow = self.eval_nodes(sub_tpl.nodes, out)
      self.parse_depth = self.parse_depth - 1
      // Per Apache Velocity 2.4.1, `#stop` inside `#parse` stops the entire outer template
      flow
    }
    @ast.EvaluateDirective(expr) => {
      let code = self.eval_expr(expr).to_vtl_string()
      if self.eval_depth >= self.config.max_evaluate_depth {
        raise @value.MaxDepthExceeded(
          "#evaluate",
          self.config.max_evaluate_depth,
        )
      }
      let sub_tpl = @parser.parse(code, gobbling=self.config.space_gobbling)
      hoist_macros(sub_tpl.nodes, self.macros)
      self.eval_depth = self.eval_depth + 1
      let flow = self.eval_nodes(sub_tpl.nodes, out)
      self.eval_depth = self.eval_depth - 1
      // Per Apache Velocity 2.4.1, `#stop` inside `#evaluate` stops the entire outer template
      flow
    }
    @ast.MacroDefDirective(name, params, body) => {
      self.macros[name] = { params, body, }
      Normal
    }
    @ast.DefineDirective(name, body) => {
      let blk : LazyBlock = {
        render: fn() {
          let buf = StringBuilder()
          let flow = self.eval_nodes(body, buf) catch { _ => Normal }
          if flow is Stop {
            self.stopped = true
          }
          buf.to_string()
        },
      }
      self.ctx.set(name, @value.Object(blk))
      Normal
    }
    @ast.MacroCallDirective(name, args, block_body, bs) =>
      self.eval_macro_call(name, args, block_body, bs, out)
  }
}

///|
fn EvalState::load_template(
  self : EvalState,
  name : String,
) -> String raise @value.VtlError {
  match self.loader {
    Some(f) =>
      match f(name) {
        Some(content) => content
        None => raise @value.TemplateNotFound(name)
      }
    None => raise @value.TemplateNotFound(name)
  }
}

///|
/// Render a reference node applying exact Velocity escaping rules:
/// - If reference is DEFINED:
///   - even `bs`: emit `bs/2` backslashes + rendered value
///   - odd `bs`: emit `(bs-1)/2` backslashes + literal `ref_expr.raw`
/// - If reference is UNDEFINED:
///   - strict mode: raise `StrictReferenceError` (unless escaped by odd backslashes? Wait: if undefined & unescaped -> StrictReferenceError)
///   - non-strict silent (`$!foo`) with `bs == 0`: emit `""`
///   - non-strict non-silent (or `bs > 0`): emit `bs` backslashes + `ref_expr.raw` verbatim (schmoo)
fn EvalState::render_ref(
  self : EvalState,
  ref_expr : @ast.RefExpr,
  bs : Int32,
  out : StringBuilder,
) -> Unit raise @value.VtlError {
  let primary = self.resolve_ref_opt(ref_expr)
  // Handle Velocity 2.x formal alternate value `${ref|default}`
  let resolved : @value.Value? = match ref_expr.alternate {
    Some(alt_expr) =>
      match primary {
        Some(v) if v.is_truthy() => Some(v)
        _ => Some(self.eval_expr(alt_expr))
      }
    None => primary
  }
  match resolved {
    Some(val) =>
      if val is @value.Null {
        if ref_expr.silent {
          if bs % 2 == 0 {
            out.write_string(repeat_bs(bs / 2))
          } else {
            out.write_string(repeat_bs((bs + 1) / 2))
            out.write_string(ref_expr.raw)
          }
          return
        }
        if self.config.strict_mode && bs % 2 == 0 {
          raise @value.StrictReferenceError(ref_expr.raw)
        }
        if bs == 0 {
          out.write_string(ref_expr.raw)
        } else if bs % 2 == 1 {
          out.write_string(repeat_bs((bs - 1) / 2))
          out.write_string(ref_expr.raw)
        } else {
          out.write_string(repeat_bs(bs / 2))
          out.write_string(ref_expr.raw)
        }
      } else if bs == 0 {
        out.write_string(val.to_vtl_string())
      } else if bs % 2 == 1 {
        out.write_string(repeat_bs((bs - 1) / 2))
        out.write_string(ref_expr.raw)
      } else {
        out.write_string(repeat_bs(bs / 2))
        out.write_string(val.to_vtl_string())
      }
    None => {
      if self.config.strict_mode {
        if bs % 2 == 1 {
          out.write_string(repeat_bs((bs - 1) / 2))
          out.write_string(ref_expr.raw)
          return
        }
        raise @value.StrictReferenceError(ref_expr.raw)
      }
      if ref_expr.silent {
        if bs % 2 == 0 {
          out.write_string(repeat_bs(bs / 2))
        } else {
          out.write_string(repeat_bs((bs + 1) / 2))
          out.write_string(ref_expr.raw)
        }
        return
      }
      // Velocity 2.4.1 escaping before undefined non-silent reference:
      // bs=0 -> $u, bs=1 -> \$u, bs=2 -> \\$u, odd bs>=3 -> (bs+1)/2 backslashes + $u
      let emit_bs = if bs >= 3 && bs % 2 == 1 { (bs + 1) / 2 } else { bs }
      out.write_string(repeat_bs(emit_bs))
      out.write_string(ref_expr.raw)
    }
  }
}

///|
/// Resolve a reference expression to `Some(Value)` if defined, or `None` if undefined.
fn EvalState::resolve_ref_opt(
  self : EvalState,
  ref_expr : @ast.RefExpr,
) -> @value.Value? raise @value.VtlError {
  let mut cur = match self.ctx.get(ref_expr.root) {
    Some(v) => v
    None => return None
  }
  for seg in ref_expr.segments {
    match seg {
      @ast.Prop(name) =>
        match cur.get_property(name) {
          Some(next) => cur = next
          None => return None
        }
      @ast.Method(name, arg_exprs) => {
        let args : Array[@value.Value] = Array(capacity=arg_exprs.length())
        for ae in arg_exprs {
          args.push(self.eval_expr(ae))
        }
        match cur.call_method(name, args) {
          Some(next) => cur = next
          None => return None
        }
      }
      @ast.Index(idx_expr) => {
        let idx_val = self.eval_expr(idx_expr)
        match cur.get_index(idx_val) {
          Some(next) => cur = next
          None => return None
        }
      }
    }
  }
  Some(cur)
}

///|
fn EvalState::assign_lvalue(
  self : EvalState,
  lval : @ast.LValue,
  val : @value.Value,
) -> Unit raise @value.VtlError {
  let segs = lval.segments
  if segs.is_empty() {
    match val {
      @value.Null => self.ctx.remove(lval.root)
      _ => self.ctx.set(lval.root, val)
    }
    return
  }
  let mut target = match self.ctx.get(lval.root) {
    Some(v) => v
    None =>
      if self.config.strict_mode {
        raise @value.StrictReferenceError("$\{lval.root}")
      } else {
        return
      }
  }
  let last_idx = segs.length() - 1
  for i = 0; i < last_idx; i = i + 1 {
    match segs[i] {
      @ast.Prop(p) =>
        match target.get_property(p) {
          Some(v) => target = v
          None => return
        }
      @ast.Index(ie) => {
        let iv = self.eval_expr(ie)
        match target.get_index(iv) {
          Some(v) => target = v
          None => return
        }
      }
      @ast.Method(m, args_expr) => {
        let args : Array[@value.Value] = []
        for ae in args_expr {
          args.push(self.eval_expr(ae))
        }
        match target.call_method(m, args) {
          Some(v) => target = v
          None => return
        }
      }
    }
  }
  match segs[last_idx] {
    @ast.Prop(p) =>
      match target {
        @value.Map(m) => m[p] = val
        _ => ()
      }
    @ast.Index(ie) => {
      let iv = self.eval_expr(ie)
      match target {
        @value.Map(m) => m[iv.to_vtl_string()] = val
        @value.List(xs) =>
          match iv.to_int64_opt() {
            Some(i64) => {
              let idx = i64.to_int()
              if idx >= 0 && idx < xs.length() {
                xs[idx] = val
              }
            }
            None => ()
          }
        _ => ()
      }
    }
    @ast.Method(_, _) => ()
  }
}

///|
fn EvalState::eval_foreach(
  self : EvalState,
  var_name : String,
  iter_expr : @ast.Expr,
  body : Array[@ast.Node],
  else_body : Array[@ast.Node]?,
  out : StringBuilder,
) -> Flow raise @value.VtlError {
  let target = self.eval_expr(iter_expr)
  let parent_meta = if self.foreach_stack.is_empty() {
    None
  } else {
    Some(self.foreach_stack[self.foreach_stack.length() - 1])
  }

  // Lazy O(1) iteration for Range(start, end) so `[0..67000000]` never OOMs!
  match target {
    @value.Range(start, end) => {
      let total = @value.range_len(start, end)
      let scope_id = self.next_scope_id
      self.next_scope_id = scope_id + 1
      let meta = ForeachMeta::new(scope_id, total, parent_meta)
      self.foreach_stack.push(meta)
      self.ctx.push_scope()
      self.ctx.set_local("foreach", @value.Object(meta))
      let mut i = 0L
      let mut exit_flow : Flow = Normal
      while i < total {
        meta.index = i
        match @value.range_get(start, end, i) {
          Some(v) => self.ctx.set_local(var_name, @value.Int(v))
          None => break
        }
        match self.eval_nodes(body, out) {
          Normal => ()
          Break(None) => break
          Break(Some(tid)) => {
            if tid != scope_id {
              exit_flow = Break(Some(tid))
            }
            break
          }
          Stop => {
            exit_flow = Stop
            break
          }
        }
        i = i + 1L
      }
      self.ctx.pop_scope()
      ignore(self.foreach_stack.pop())
      return exit_flow
    }
    _ => ()
  }

  let items : Array[@value.Value]? = match target {
    @value.List(xs) => Some(xs)
    @value.Map(m) => {
      let vals : Array[@value.Value] = []
      for entry in m {
        vals.push(entry.1)
      }
      Some(vals)
    }
    @value.Object(obj) => obj.as_iterable()
    _ => None
  }

  match items {
    None =>
      match else_body {
        Some(eb) => self.eval_nodes(eb, out)
        None => Normal
      }
    Some(xs) => {
      if xs.is_empty() {
        return match else_body {
          Some(eb) => self.eval_nodes(eb, out)
          None => Normal
        }
      }
      let scope_id = self.next_scope_id
      self.next_scope_id = scope_id + 1
      let meta = ForeachMeta::new(scope_id, xs.length().to_int64(), parent_meta)
      self.foreach_stack.push(meta)
      self.ctx.push_scope()
      self.ctx.set_local("foreach", @value.Object(meta))
      let mut exit_flow : Flow = Normal
      for i = 0; i < xs.length(); i = i + 1 {
        meta.index = i.to_int64()
        self.ctx.set_local(var_name, xs[i])
        match self.eval_nodes(body, out) {
          Normal => ()
          Break(None) => break
          Break(Some(tid)) => {
            if tid != scope_id {
              exit_flow = Break(Some(tid))
            }
            break
          }
          Stop => {
            exit_flow = Stop
            break
          }
        }
      }
      self.ctx.pop_scope()
      ignore(self.foreach_stack.pop())
      exit_flow
    }
  }
}

///|
fn EvalState::eval_macro_call(
  self : EvalState,
  name : String,
  arg_exprs : Array[@ast.Expr],
  block_body : Array[@ast.Node]?,
  tag : Int32,
  out : StringBuilder,
) -> Flow raise @value.VtlError {
  let mdef = match self.macros.get(name) {
    Some(m) => m
    None =>
      if tag == -1 {
        out.write_string("#\{name}")
        return Normal
      } else if tag == -2 {
        out.write_string("#{\{name}}")
        return Normal
      } else if self.config.strict_mode || block_body is Some(_) {
        raise @value.EvalError("undefined macro '#\{name}'")
      } else {
        out.write_string("#\{name}(")
        for i = 0; i < arg_exprs.length(); i = i + 1 {
          if i > 0 {
            out.write_string(", ")
          }
          out.write_string(self.eval_expr(arg_exprs[i]).to_vtl_string())
        }
        out.write_char(')')
        return Normal
      }
  }
  let mut min_required = 0
  for p in mdef.params {
    if p.default_val is None {
      min_required = min_required + 1
    }
  }
  let given = arg_exprs.length()
  if self.config.strict_macro_args &&
    (given < min_required || given > mdef.params.length()) {
    raise @value.MacroArityError(name, mdef.params.length(), given)
  }
  if self.macro_depth >= self.config.max_macro_depth {
    raise @value.MaxDepthExceeded("#\{name}", self.config.max_macro_depth)
  }
  let arg_vals : Array[@value.Value] = Array(capacity=given)
  for ae in arg_exprs {
    arg_vals.push(self.eval_expr(ae))
  }
  self.macro_depth = self.macro_depth + 1
  self.ctx.push_scope()
  for i = 0; i < mdef.params.length(); i = i + 1 {
    let p = mdef.params[i]
    let bound = if i < arg_vals.length() {
      arg_vals[i]
    } else {
      match p.default_val {
        Some(def_expr) => self.eval_expr(def_expr)
        None => @value.Null
      }
    }
    self.ctx.set_local(p.name, bound)
  }
  match block_body {
    Some(b_nodes) => {
      let blk : LazyBlock = {
        render: fn() {
          let buf = StringBuilder()
          let flow = self.eval_nodes(b_nodes, buf) catch { _ => Normal }
          if flow is Stop {
            self.stopped = true
          }
          buf.to_string()
        },
      }
      self.ctx.set_local("bodyContent", @value.Object(blk))
    }
    None => ()
  }
  let flow = self.eval_nodes(mdef.body, out)
  self.ctx.pop_scope()
  self.macro_depth = self.macro_depth - 1
  // `#break` exits the macro cleanly; `#stop` propagates
  match flow {
    Break(None) => Normal
    other => other
  }
}

///|
fn EvalState::eval_expr(
  self : EvalState,
  expr : @ast.Expr,
) -> @value.Value raise @value.VtlError {
  match expr {
    @ast.NullLit => @value.Null
    @ast.BoolLit(b) => @value.Bool(b)
    @ast.IntLit(n) => @value.Int(n)
    @ast.FloatLit(f) => @value.Float(f)
    @ast.StrLit(s, interpolated) =>
      if !interpolated ||
        (!s.contains("$") && !s.contains("#") && !s.contains("\\")) {
        @value.Str(s)
      } else {
        let sub_tpl = @parser.parse(s, gobbling=@parser.SpaceGobbling::None)
        let buf = StringBuilder()
        ignore(self.eval_nodes(sub_tpl.nodes, buf))
        @value.Str(buf.to_string())
      }
    @ast.RangeLit(a_expr, b_expr) => {
      let av = self.eval_expr(a_expr)
      let bv = self.eval_expr(b_expr)
      match (av.to_int64_opt(), bv.to_int64_opt()) {
        (Some(a), Some(b)) => @value.Range(a, b)
        _ => @value.Null
      }
    }
    @ast.ListLit(items) => {
      let out : Array[@value.Value] = Array(capacity=items.length())
      for item in items {
        out.push(self.eval_expr(item))
      }
      @value.List(out)
    }
    @ast.MapLit(entries) => {
      let m : Map[String, @value.Value] = Map([])
      for entry in entries {
        let k = self.eval_expr(entry.0).to_vtl_string()
        let v = self.eval_expr(entry.1)
        m[k] = v
      }
      @value.Map(m)
    }
    @ast.Ref(ref_expr) => {
      let primary = self.resolve_ref_opt(ref_expr)
      match ref_expr.alternate {
        Some(alt_expr) =>
          match primary {
            Some(v) if v.is_truthy() => v
            _ => self.eval_expr(alt_expr)
          }
        None =>
          match primary {
            Some(v) => v
            None =>
              if self.config.strict_mode && !ref_expr.silent {
                raise @value.StrictReferenceError(ref_expr.raw)
              } else {
                @value.Null
              }
          }
      }
    }
    @ast.Unary(op, inner) => {
      let v = self.eval_expr(inner)
      match op {
        @ast.Not => @value.Bool(!v.is_truthy())
        @ast.Neg =>
          match v {
            @value.Int(n) => @value.Int(-n)
            @value.Float(f) => @value.Float(-f)
            _ => @value.Null
          }
      }
    }
    @ast.Binary(op, lhs_expr, rhs_expr) => {
      // Short-circuit logical operators
      match op {
        @ast.And => {
          let lv = self.eval_expr(lhs_expr)
          if !lv.is_truthy() {
            return @value.Bool(false)
          }
          return @value.Bool(self.eval_expr(rhs_expr).is_truthy())
        }
        @ast.Or => {
          let lv = self.eval_expr(lhs_expr)
          if lv.is_truthy() {
            return @value.Bool(true)
          }
          return @value.Bool(self.eval_expr(rhs_expr).is_truthy())
        }
        _ => ()
      }
      let lv = self.eval_expr(lhs_expr)
      let rv = self.eval_expr(rhs_expr)
      match op {
        @ast.Add =>
          match (lv, rv) {
            (@value.Str(a), b) => @value.Str(a + b.to_vtl_string())
            (a, @value.Str(b)) => @value.Str(a.to_vtl_string() + b)
            (@value.Int(a), @value.Int(b)) => @value.Int(a + b)
            _ =>
              match (lv.to_double_opt(), rv.to_double_opt()) {
                (Some(a), Some(b)) => @value.Float(a + b)
                _ => @value.Null
              }
          }
        @ast.Sub =>
          match (lv, rv) {
            (@value.Int(a), @value.Int(b)) => @value.Int(a - b)
            _ =>
              match (lv.to_double_opt(), rv.to_double_opt()) {
                (Some(a), Some(b)) => @value.Float(a - b)
                _ => @value.Null
              }
          }
        @ast.Mul =>
          match (lv, rv) {
            (@value.Int(a), @value.Int(b)) => @value.Int(a * b)
            _ =>
              match (lv.to_double_opt(), rv.to_double_opt()) {
                (Some(a), Some(b)) => @value.Float(a * b)
                _ => @value.Null
              }
          }
        @ast.Div =>
          match (lv, rv) {
            (@value.Int(a), @value.Int(b)) =>
              if b == 0L {
                if self.config.strict_mode {
                  raise @value.DivisionByZero
                } else {
                  @value.Null
                }
              } else {
                @value.Int(a / b)
              }
            _ =>
              match (lv.to_double_opt(), rv.to_double_opt()) {
                (Some(a), Some(b)) =>
                  if b == 0.0 {
                    if self.config.strict_mode {
                      raise @value.DivisionByZero
                    } else {
                      @value.Null
                    }
                  } else {
                    @value.Float(a / b)
                  }
                _ => @value.Null
              }
          }
        @ast.Mod =>
          match (lv, rv) {
            (@value.Int(a), @value.Int(b)) =>
              if b == 0L {
                if self.config.strict_mode {
                  raise @value.DivisionByZero
                } else {
                  @value.Null
                }
              } else {
                @value.Int(a % b)
              }
            _ =>
              match (lv.to_double_opt(), rv.to_double_opt()) {
                (Some(a), Some(b)) =>
                  if b == 0.0 {
                    if self.config.strict_mode {
                      raise @value.DivisionByZero
                    } else {
                      @value.Null
                    }
                  } else {
                    @value.Float(a % b)
                  }
                _ => @value.Null
              }
          }
        @ast.Eq => @value.Bool(lv.vtl_eq(rv))
        @ast.Ne => @value.Bool(!lv.vtl_eq(rv))
        @ast.Lt =>
          @value.Bool(
            match lv.vtl_cmp(rv) {
              Some(c) => c < 0
              None => false
            },
          )
        @ast.Le =>
          @value.Bool(
            match lv.vtl_cmp(rv) {
              Some(c) => c <= 0
              None => false
            },
          )
        @ast.Gt =>
          @value.Bool(
            match lv.vtl_cmp(rv) {
              Some(c) => c > 0
              None => false
            },
          )
        @ast.Ge =>
          @value.Bool(
            match lv.vtl_cmp(rv) {
              Some(c) => c >= 0
              None => false
            },
          )
        @ast.And | @ast.Or => @value.Bool(false)
      }
    }
  }
}
