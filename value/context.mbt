///|
/// Scoped VTL template evaluation context.
///
/// Maintains a stack of lexical/local scopes on top of the root global map:
/// - `set(name, val)` updates the innermost scope that already binds `name`, or
///   sets in the root global scope (matching standard Velocity `#set` visibility).
/// - `set_local(name, val)` binds strictly in the top local scope (used for
///   `#foreach` loop variables, `$foreach`, and `#macro` parameters).
pub struct Context {
  priv scopes : Array[Map[String, Value]]
}

///|
/// Create an empty `Context` with a single global scope.
pub fn Context::new() -> Context {
  { scopes: [{}], }
}

///|
/// Create a `Context` pre-populated with `entries` in the global scope.
pub fn Context::from_map(entries : Map[String, Value]) -> Context {
  let root : Map[String, Value] = Map([])
  for entry in entries {
    root[entry.0] = entry.1
  }
  { scopes: [root], }
}

///|
/// Push a new local scope (for `#foreach` or `#macro`).
pub fn Context::push_scope(self : Context) -> Unit {
  self.scopes.push({})
}

///|
/// Pop the top local scope (never pops the root global scope).
pub fn Context::pop_scope(self : Context) -> Unit {
  if self.scopes.length() > 1 {
    ignore(self.scopes.pop())
  }
}

///|
/// Look up a variable from innermost scope outward to global scope.
pub fn Context::get(self : Context, name : String) -> Value? {
  let mut i = self.scopes.length() - 1
  while i >= 0 {
    match self.scopes[i].get(name) {
      Some(v) => return Some(v)
      None => ()
    }
    i = i - 1
  }
  None
}

///|
/// Whether `name` is defined in any active scope.
pub fn Context::contains(self : Context, name : String) -> Bool {
  self.get(name) is Some(_)
}

///|
/// Bind `name` in the global scope (or update it if shadowed in a local scope).
/// In Velocity, `#set($x = null)` removes `$x` from the context if setting to `Null`?
/// In Velocity 2.x, `#set($x = null)` assigns `Null` (or removes); we store `Null`
/// if explicit or remove via `remove`. Here `set` stores the value directly;
/// `#set` handles null semantics cleanly.
pub fn Context::set(self : Context, name : String, value : Value) -> Unit {
  // Per Apache Velocity 2.4.1 default (velocimacro.context.localscope=false),
  // `#set` updates the global scope AND any shadowing local binding.
  self.scopes[0][name] = value
  let mut i = self.scopes.length() - 1
  while i > 0 {
    if self.scopes[i].contains(name) {
      self.scopes[i][name] = value
    }
    i = i - 1
  }
}

///|
/// Bind `name` strictly in the innermost (current) scope.
pub fn Context::set_local(self : Context, name : String, value : Value) -> Unit {
  let top = self.scopes.length() - 1
  self.scopes[top][name] = value
}

///|
/// Remove `name` from the innermost scope that contains it.
pub fn Context::remove(self : Context, name : String) -> Unit {
  let mut i = self.scopes.length() - 1
  while i >= 0 {
    if self.scopes[i].contains(name) {
      self.scopes[i].remove(name)
      return
    }
    i = i - 1
  }
}
