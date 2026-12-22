///|
struct DemoUser {
  name : String
  age : Int32
}

///|
impl @value.VtlObject for DemoUser with fn get_property(self, prop) {
  match prop {
    "name" => Some(@value.Str(self.name))
    "age" => Some(@value.Int(self.age.to_int64()))
    _ => None
  }
}

///|
impl @value.VtlObject for DemoUser with fn call_method(self, name, args) {
  match name {
    "greet" => {
      let prefix = if args.length() >= 1 {
        args[0].to_vtl_string()
      } else {
        "Hello"
      }
      Some(@value.Str("\{prefix}, \{self.name}!"))
    }
    _ => None
  }
}

///|
impl @value.VtlObject for DemoUser with fn to_vtl_string(self) {
  "User(\{self.name})"
}

///|
test "Value formatting, truthiness, equality, and lazy Range" {
  assert_eq(@value.Int(42L).to_vtl_string(), "42")
  assert_eq(@value.Bool(true).to_vtl_string(), "true")
  assert_eq(
    @value.List([@value.Int(1L), @value.Str("a")]).to_vtl_string(),
    "[1, a]",
  )
  assert_true(@value.Int(1L).vtl_eq(@value.Float(1.0)))
  assert_false(@value.Null.is_truthy())
  assert_false(@value.Bool(false).is_truthy())
  assert_true(@value.Str("ok").is_truthy())

  // Lazy range supports huge bounds without OOM
  let big = @value.Range(0L, 67000000L)
  assert_eq(@value.range_len(0L, 67000000L), 67000001L)
  assert_eq(
    big.get_index(@value.Int(100L)).map(fn(v) { v.to_vtl_string() }),
    Some("100"),
  )
  let desc = @value.Range(5L, 1L)
  assert_eq(
    desc.get_index(@value.Int(0L)).map(fn(v) { v.to_vtl_string() }),
    Some("5"),
  )
  assert_eq(
    desc.get_index(@value.Int(4L)).map(fn(v) { v.to_vtl_string() }),
    Some("1"),
  )
}

///|
test "Value built-in methods and custom VtlObject dispatch" {
  let s = @value.Str("  Hello World  ")
  assert_eq(
    s.call_method("trim", []).map(fn(v) { v.to_vtl_string() }),
    Some("Hello World"),
  )
  assert_eq(
    @value.Str("abc")
    .call_method("toUpperCase", [])
    .map(fn(v) { v.to_vtl_string() }),
    Some("ABC"),
  )

  let u = @value.Object({ name: "Alice", age: 30, })
  assert_eq(
    u.get_property("name").map(fn(v) { v.to_vtl_string() }),
    Some("Alice"),
  )
  assert_eq(
    u.call_method("greet", [@value.Str("Hi")]).map(fn(v) { v.to_vtl_string() }),
    Some("Hi, Alice!"),
  )
}

///|
test "Context lexical scoping and global #set visibility" {
  let ctx = @value.Context::new()
  ctx.set("x", @value.Int(1L))
  ctx.push_scope()
  ctx.set_local("i", @value.Int(10L))
  ctx.set("y", @value.Int(2L)) // goes to global scope
  assert_eq(ctx.get("i").map(fn(v) { v.to_vtl_string() }), Some("10"))
  ctx.pop_scope()
  assert_true(ctx.get("i") is None)
  assert_eq(ctx.get("y").map(fn(v) { v.to_vtl_string() }), Some("2"))
}
