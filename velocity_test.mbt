///|
test "root velocity facade render and render_strict" {
  let ctx = @velocity.Context::new()
  ctx.set("lang", @velocity.Value::Str("MoonBit"))
  assert_eq(
    @velocity.render("Hello $lang! $missing $!missing", ctx),
    "Hello MoonBit! $missing ",
  )
  assert_eq(@velocity.render_strict("Hello $lang!", ctx), "Hello MoonBit!")

  let strict_err : Result[String, @velocity.VtlError] = Ok(
    @velocity.render_strict("Hello $missing!", ctx),
  ) catch {
    e => Err(e)
  }
  assert_eq(
    strict_err,
    Err(@velocity.VtlError::StrictReferenceError("$missing")),
  )
}
