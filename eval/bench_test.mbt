///|
test "bench: compile and render VTL loop template" (b : @bench.T) {
  let eng = @eval.Engine::new()
  let tpl_src =
    #|#set($sum = 0)
    #|#foreach($i in [1..50])
    #|#set($sum = $sum + $i)
    #|#if($foreach.last)total=$sum#end
    #|#end
  b.bench(fn() {
    let ctx = @value.Context::new()
    b.keep(eng.render(tpl_src, ctx) catch { _ => "" })
  })
}

///|
test "bench: render precompiled VTL template" (b : @bench.T) {
  let eng = @eval.Engine::new()
  let tpl_src =
    #|#set($sum = 0)
    #|#foreach($i in [1..50])
    #|#set($sum = $sum + $i)
    #|#if($foreach.last)total=$sum#end
    #|#end
  let compiled = eng.compile(tpl_src)
  b.bench(fn() {
    let ctx = @value.Context::new()
    b.keep(eng.render_template(compiled, ctx) catch { _ => "" })
  })
}
