///|
/// Unary operators in VTL expressions.
#derive(Eq, Debug)
pub(all) enum UnaryOp {
  Neg // -x
  Not // !x / not x
}

///|
/// Binary operators in VTL expressions.
#derive(Eq, Debug)
pub(all) enum BinaryOp {
  Add // +
  Sub // -
  Mul // *
  Div // /
  Mod // %
  Eq // == / eq
  Ne // != / ne
  Lt // <  / lt
  Le // <= / le
  Gt // >  / gt
  Ge // >= / ge
  And // && / and
  Or // || / or
}

///|
/// Navigation segment on a VTL reference (`$a.b`, `$a.b(x, y)`, `$a[i]`).
#derive(Eq, Debug)
pub(all) enum RefSegment {
  Prop(String)
  Method(String, Array[Expr])
  Index(Expr)
}

///|
/// Parsed VTL reference (`$foo`, `${foo}`, `$!foo`, `$!{foo}`, `${!foo}`, `$foo.bar(1)[0]`).
/// `raw` preserves the exact original VTL text so undefined non-silent references
/// render verbatim in default (non-strict) mode.
#derive(Eq, Debug)
pub(all) struct RefExpr {
  silent : Bool
  formal : Bool
  raw : String
  root : String
  segments : Array[RefSegment]
  alternate : Expr?
  pos : @value.Pos
}

///|
/// Assignment target for `#set($lhs = expr)`.
#derive(Eq, Debug)
pub(all) struct LValue {
  root : String
  segments : Array[RefSegment]
  pos : @value.Pos
}

///|
/// VTL expression AST.
#derive(Eq, Debug)
pub(all) enum Expr {
  NullLit
  BoolLit(Bool)
  IntLit(Int64)
  FloatLit(Double)
  StrLit(String, Bool) // (content, interpolated: true for "...", false for '...')
  RangeLit(Expr, Expr)
  ListLit(Array[Expr])
  MapLit(Array[(Expr, Expr)])
  Ref(RefExpr)
  Unary(UnaryOp, Expr)
  Binary(BinaryOp, Expr, Expr)
}

///|
/// Parameter definition in `#macro(name $p1 $p2 = default)`.
#derive(Eq, Debug)
pub(all) struct MacroParam {
  name : String
  default_val : Expr?
}

///|
/// VTL template node.
#derive(Eq, Debug)
pub(all) enum Node {
  Text(String)
  LiteralBlock(String) // #[[ ... ]]#
  Comment // ## ... or #* ... *# (stripped during rendering; preserved pre-gobbling)
  RefNode(RefExpr, Int32) // (reference, preceding backslash count)
  SetDirective(LValue, Expr)
  IfDirective(Array[(Expr, Array[Node])], Array[Node]?)
  ForeachDirective(String, Expr, Array[Node], Array[Node]?)
  BreakDirective(Expr?)
  StopDirective
  IncludeDirective(Array[Expr])
  ParseDirective(Expr)
  MacroDefDirective(String, Array[MacroParam], Array[Node])
  MacroCallDirective(String, Array[Expr], Array[Node]?, Int32) // (name, args, block_body?, backslashes)
  DefineDirective(String, Array[Node])
  EvaluateDirective(Expr)
}

///|
/// Compiled VTL template representation.
#derive(Eq, Debug)
pub struct Template {
  nodes : Array[Node]
}

///|
/// Create a `Template` from its root node list.
pub fn Template::new(nodes : Array[Node]) -> Template {
  { nodes, }
}
