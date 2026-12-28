///|
/// Metadata object exposed as `$foreach` inside `#foreach` loops
/// (supporting `count`, `index`, `first`, `last`, `hasNext`, `parent`, `topmost`).
pub struct ForeachMeta {
  priv id : Int32
  priv mut index : Int64
  priv total : Int64
  priv parent : ForeachMeta?
}

///|
fn ForeachMeta::new(
  id : Int32,
  total : Int64,
  parent : ForeachMeta?,
) -> ForeachMeta {
  { id, index: 0L, total, parent, }
}

///|
fn ForeachMeta::topmost(self : ForeachMeta) -> ForeachMeta {
  match self.parent {
    Some(p) => p.topmost()
    None => self
  }
}

///|
impl @value.VtlObject for ForeachMeta with fn get_property(self, prop) {
  match prop {
    "index" => Some(@value.Int(self.index))
    "count" => Some(@value.Int(self.index + 1L))
    "first" => Some(@value.Bool(self.index == 0L))
    "last" => Some(@value.Bool(self.index + 1L >= self.total))
    "hasNext" => Some(@value.Bool(self.index + 1L < self.total))
    "parent" =>
      match self.parent {
        Some(p) => Some(@value.Object(p))
        None => Some(@value.Null)
      }
    "topmost" => Some(@value.Object(self.topmost()))
    _ => None
  }
}

///|
impl @value.VtlObject for ForeachMeta with fn call_method(self, name, _args) {
  match name {
    "getIndex" => Some(@value.Int(self.index))
    "getCount" => Some(@value.Int(self.index + 1L))
    "isFirst" | "getFirst" => Some(@value.Bool(self.index == 0L))
    "isLast" | "getLast" => Some(@value.Bool(self.index + 1L >= self.total))
    "hasNext" | "getHasNext" => Some(@value.Bool(self.index + 1L < self.total))
    "getParent" =>
      match self.parent {
        Some(p) => Some(@value.Object(p))
        None => Some(@value.Null)
      }
    "getTopmost" => Some(@value.Object(self.topmost()))
    "__scope_id" => Some(@value.Int(self.id.to_int64()))
    _ => None
  }
}

///|
impl @value.VtlObject for ForeachMeta with fn to_vtl_string(self) {
  "foreach[index=\{self.index}, count=\{self.index + 1L}]"
}

///|
/// Lazy renderable block object created by `#define($name) ... #end`
/// and `$bodyContent` in block macros (`#@name() ... #end`).
priv struct LazyBlock {
  render : () -> String
}

///|
impl @value.VtlObject for LazyBlock with fn get_property(_self, _prop) {
  None
}

///|
impl @value.VtlObject for LazyBlock with fn call_method(self, name, _args) {
  match name {
    "toString" => Some(@value.Str((self.render)()))
    _ => None
  }
}

///|
impl @value.VtlObject for LazyBlock with fn to_vtl_string(self) {
  (self.render)()
}
