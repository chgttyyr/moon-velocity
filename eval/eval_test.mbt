///|
struct ProductObj {
  title : String
  price : Int64
}

///|
impl @value.VtlObject for ProductObj with fn get_property(self, prop) {
  match prop {
    "title" => Some(@value.Str(self.title))
    "price" => Some(@value.Int(self.price))
    _ => None
  }
}

///|
impl @value.VtlObject for ProductObj with fn call_method(self, name, args) {
  match name {
    "discount" =>
      if args.length() >= 1 {
        match args[0].to_int64_opt() {
          Some(pct) => Some(@value.Int(self.price * (100L - pct) / 100L))
          None => None
        }
      } else {
        None
      }
    _ => None
  }
}

///|
impl @value.VtlObject for ProductObj with fn to_vtl_string(self) {
  "\{self.title}(\{self.price})"
}

///|
test "undefined references: verbatim default, silent empty, strict error" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  // Default non-strict mode: undefined renders verbatim; silent renders "";
  // `${!baz}` is literal text in Velocity 2.4.1 (formal quiet is `$!{bar}`)
  assert_eq(
    eng.render("$foo ${bar} $!foo $!{bar} ${!baz}", ctx),
    "$foo ${bar}   ${!baz}",
  )

  // Strict mode: undefined raises StrictReferenceError
  let strict_eng = @eval.Engine::new(config=@eval.EngineConfig::strict())
  let r1 : Result[String, @value.VtlError] = Ok(
    strict_eng.render("$undef", ctx),
  ) catch {
    e => Err(e)
  }
  assert_eq(r1, Err(@value.StrictReferenceError("$undef")))

  let r2 : Result[String, @value.VtlError] = Ok(
    strict_eng.render("#if($undef)yes#end", ctx),
  ) catch {
    e => Err(e)
  }
  assert_eq(r2, Err(@value.StrictReferenceError("$undef")))
}

///|
test "backslash escaping rules for defined vs undefined references and directives" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  // Undefined $foo -> all backslashes + $foo verbatim
  assert_eq(eng.render("$foo|\\$foo|\\\\$foo", ctx), "$foo|\\$foo|\\\\$foo")
  // Non-directive #woogie -> backslashes verbatim
  assert_eq(eng.render("\\#woogie|\\\\#woogie", ctx), "\\#woogie|\\\\#woogie")

  // Defined $foo = "bar" -> alternating escape/render
  ctx.set("foo", @value.Str("bar"))
  assert_eq(
    eng.render("$foo|\\$foo|\\\\$foo|\\\\\\$foo|\\\\\\\\$foo", ctx),
    "bar|$foo|\\bar|\\$foo|\\\\bar",
  )

  // Directive escaping
  assert_eq(eng.render("\\#if(true) hi \\#end", ctx), "#if(true) hi #end")
  assert_eq(eng.render("\\\\#if(true) hi \\\\#end", ctx), "\\ hi \\")
  assert_eq(
    eng.render("\\\\\\#if(true) hi \\\\\\#end", ctx),
    "\\#if(true) hi \\#end",
  )
}

///|
test "comments, literal blocks, and lines whitespace gobbling" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  let tpl =
    #|## single line comment
    #|#* block
    #|   comment *#
    #|#set($x = "ok")
    #|#if ($x == "ok")
    #|  result=$x
    #|#end
    #|#[[$x #if(true)]]#
  assert_eq(eng.render(tpl, ctx), "\n  result=ok\n$x #if(true)")
}

///|
test "#foreach with $foreach metadata, nested parent/topmost, #else, #break, #stop" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  let tpl =
    #|#foreach($x in ["a", "b", "c"])
    #|$foreach.count/$foreach.index/$foreach.first/$foreach.last/$foreach.hasNext:$x
    #|#end
  assert_eq(
    eng.render(tpl, ctx),
    "1/0/true/false/true:a\n2/1/false/false/true:b\n3/2/false/true/false:c\n",
  )

  // Nested foreach parent/topmost
  let nested =
    #|#foreach($i in [1..2])#foreach($j in [10..11])$foreach.parent.count:$foreach.count=$i,$j; #end#end
  assert_eq(eng.render(nested, ctx), "1:1=1,10; 1:2=1,11; 2:1=2,10; 2:2=2,11; ")

  // #foreach #else on empty list
  assert_eq(eng.render("#foreach($x in [])item#else empty#end", ctx), " empty")

  // #break stops loop, #stop stops template
  assert_eq(
    eng.render("#foreach($i in [1..5])#if($i==3)#break#end$i#end!", ctx),
    "12!",
  )
  assert_eq(eng.render("before#stop after", ctx), "before")
}

///|
test "#macro, #velocimacro defaults, block macro #@name with $bodyContent, #define, #evaluate" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  let tpl =
    #|#macro(greet $who $punct = "!")Hello $who$punct#end
    #|#greet("MoonBit") / #greet("VTL", "?")
    #|#velocimacro(box $title)<$title>$!bodyContent</$title>#end
    #|#@box("h1")Welcome#end
    #|#set($v = 1)
    #|#define($lazy)val=$v#end
    #|#set($v = 99)
    #|$lazy
    #|#evaluate("#set($e = 6 * 7)$e")
  assert_eq(
    eng.render(tpl, ctx),
    "Hello MoonBit! / Hello VTL?\n<h1>Welcome</h1>\nval=99\n42",
  )
}

///|
test "#include and #parse via TemplateLoader callback and custom VtlObject" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  ctx.set("item", @value.Object({ title: "Book", price: 200L, }))
  let loader : @eval.TemplateLoader = fn(name) {
    match name {
      "raw.txt" => Some("$item.title (unparsed)")
      "sub.vm" => Some("$item.title -> $item.discount(10)")
      _ => None
    }
  }
  assert_eq(
    eng.render("#include('raw.txt') | #parse('sub.vm')", ctx, loader~),
    "$item.title (unparsed) | Book -> 180",
  )
}

///|
test "negative runtime tests: macro arity, missing template, division by zero, recursion limit" {
  let eng = @eval.Engine::new()
  let strict = @eval.Engine::new(config=@eval.EngineConfig::strict())
  let ctx = @value.Context::new()

  // Non-strict macro arity is lenient (Velocity 2.4.1 default); strict raises MacroArityError
  assert_eq(eng.render("#macro(m $a $b)$a$b#end#m(1)", ctx), "1$b")
  let arity : Result[String, @value.VtlError] = Ok(
    strict.render("#macro(m $a $b)$a$b#end#m(1)", ctx),
  ) catch {
    e => Err(e)
  }
  assert_eq(arity, Err(@value.MacroArityError("m", 2, 1)))

  // Missing template in #include / #parse
  let missing : Result[String, @value.VtlError] = Ok(
    eng.render("#parse('nope.vm')", ctx),
  ) catch {
    e => Err(e)
  }
  assert_eq(missing, Err(@value.TemplateNotFound("nope.vm")))

  // Non-strict division by zero evaluates to null (leaves $x unset); strict raises DivisionByZero
  assert_eq(eng.render("#set($x = 10 / 0)$!x", ctx), "")
  let div0 : Result[String, @value.VtlError] = Ok(
    strict.render("#set($x = 10 / 0)", ctx),
  ) catch {
    e => Err(e)
  }
  assert_eq(div0, Err(@value.DivisionByZero))

  // Infinite macro recursion guarded by max_macro_depth
  let rec : Result[String, @value.VtlError] = Ok(
    eng.render("#macro(inf)#inf()#end#inf()", ctx),
  ) catch {
    e => Err(e)
  }
  assert_true(rec is Err(@value.MaxDepthExceeded(_, _)))
}

///|
test "macro hoisting, real recursion, and #stop propagating from #parse/#evaluate/#define" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()

  // Forward-referenced macro call (including macro nested inside #if)
  let hoisted =
    #|#banner("Top")
    #|#if(true)
    #|  #macro(banner $t)[$t]#end
    #|#end
  assert_eq(eng.render(hoisted, ctx), "[Top]\n")

  // Recursive macro with proper lexical parameter scoping
  let countdown =
    #|#macro(cd $n)#if($n > 0)$n,#set($next = $n - 1)#cd($next)#else go!#end#end#cd(3)
  assert_eq(eng.render(countdown, ctx), "3,2,1, go!")

  // #stop inside #parse / #evaluate / #define stops the entire outer template (Velocity 2.4.1)
  let loader : @eval.TemplateLoader = fn(name) {
    if name == "part.vm" {
      Some("A#stop B")
    } else {
      None
    }
  }
  assert_eq(eng.render("[#parse('part.vm')]-C", ctx, loader~), "[A")
  assert_eq(eng.render("[#evaluate('X#stop Y')]-Z", ctx), "[X")
  assert_eq(eng.render("#define($d)P#stop Q#end[$d]-R", ctx), "[P")
}

///|
test "strict mode edge cases and whitespace gobbling modes (Lines vs Bc vs None)" {
  let strict = @eval.Engine::new(config=@eval.EngineConfig::strict())
  let ctx = @value.Context::new()
  ctx.set("item", @value.Object({ title: "Pen", price: 10L, }))
  ctx.set("nullable", @value.Null)

  // Defined null with silent $!nullable outputs "" even in strict mode
  assert_eq(strict.render("[$!nullable]", ctx), "[]")
  // Undefined property / method on defined object raises StrictReferenceError
  let bad_prop : Result[String, @value.VtlError] = Ok(
    strict.render("$item.unknownProp", ctx),
  ) catch {
    e => Err(e)
  }
  assert_eq(bad_prop, Err(@value.StrictReferenceError("$item.unknownProp")))

  let bad_meth : Result[String, @value.VtlError] = Ok(
    strict.render("$item.noSuchMethod()", ctx),
  ) catch {
    e => Err(e)
  }
  assert_eq(bad_meth, Err(@value.StrictReferenceError("$item.noSuchMethod()")))

  // Gobbling modes comparison on indented #if (Lines vs Structured vs Bc vs None)
  let src = "<div>\n  #if(true)\n    <p>hi</p>\n    <p>ok</p>\n  #end\n</div>\n"
  let e_lines = @eval.Engine::new()
  let e_structured = @eval.Engine::new(config={
    ..@eval.EngineConfig::default(),
    space_gobbling: @parser.SpaceGobbling::Structured,
  })
  let e_bc = @eval.Engine::new(config={
    ..@eval.EngineConfig::default(),
    space_gobbling: @parser.SpaceGobbling::Bc,
  })
  let e_none = @eval.Engine::new(config={
    ..@eval.EngineConfig::default(),
    space_gobbling: @parser.SpaceGobbling::None,
  })
  assert_eq(
    e_lines.render(src, ctx),
    "<div>\n    <p>hi</p>\n    <p>ok</p>\n</div>\n",
  )
  assert_eq(
    e_structured.render(src, ctx),
    "<div>\n  <p>hi</p>\n  <p>ok</p>\n</div>\n",
  )
  assert_eq(
    e_bc.render(src, ctx),
    "<div>\n      <p>hi</p>\n    <p>ok</p>\n  </div>\n",
  )
  assert_eq(
    e_none.render(src, ctx),
    "<div>\n  \n    <p>hi</p>\n    <p>ok</p>\n  \n</div>\n",
  )

  // Non-strict unknown #macro(...) renders as schmoo text; strict raises EvalError
  assert_eq(e_lines.render("#unknownMacro(1, 2)", ctx), "#unknownMacro(1, 2)")
  let strict_macro : Result[String, @value.VtlError] = Ok(
    strict.render("#unknownMacro(1)", ctx),
  ) catch {
    e => Err(e)
  }
  assert_true(strict_macro is Err(@value.EvalError(_)))

  // Strict mode allows explicitly escaped \$undef while rejecting unescaped $undef
  assert_eq(strict.render("\\$undef", ctx), "$undef")
  let strict_double : Result[String, @value.VtlError] = Ok(
    strict.render("\\\\$undef", ctx),
  ) catch {
    e => Err(e)
  }
  assert_eq(strict_double, Err(@value.StrictReferenceError("$undef")))
}

///|
test "Velocity 2.4.1 conformance: ${ref|default}, #include space args, #break($scope), escaping, and range[-1]" {
  let eng = @eval.Engine::new()
  let strict = @eval.Engine::new(config=@eval.EngineConfig::strict())
  let ctx = @value.Context::new()
  ctx.set("empty", @value.Str(""))
  ctx.set("zero", @value.Int(0L))
  ctx.set("flag", @value.Bool(false))
  ctx.set("real", @value.Str("ok"))

  // 1. Formal reference alternate/default value `${ref|alternate}`
  assert_eq(
    eng.render(
      "${undef|'fb'}|${empty|'e'}|${zero|42}|${flag|'no'}|${real|'ignored'}", ctx,
    ),
    "fb|e|42|no|ok",
  )
  assert_eq(strict.render("${undef|'safe'}", ctx), "safe")

  // 2. `#include` with space-separated arguments
  let loader : @eval.TemplateLoader = fn(name) {
    match name {
      "a.txt" => Some("AA")
      "b.txt" => Some("BB")
      _ => None
    }
  }
  assert_eq(eng.render("#include('a.txt' 'b.txt')", ctx, loader~), "AABB")

  // 3. `#break($foreach.parent)` breaks outer loop cleanly
  let break_outer =
    #|#foreach($i in [1..3])#foreach($j in [1..3])$i-$j;#if($i == 2 && $j == 1)#break($foreach.parent)#end#end#end
  assert_eq(eng.render(break_outer, ctx), "1-1;1-2;1-3;2-1;")

  // 4. Velocity 2.4.1 backslash escaping for undefined & silent undefined refs
  assert_eq(
    eng.render("\\\\\\$undef|\\\\$!undef|\\$!undef", ctx),
    "\\\\$undef|\\|\\$!undef",
  )

  // 5. Negative index on Range + string relational comparison returns false
  assert_eq(eng.render("#set($r = [10..15])$r[-1]", ctx), "15")
  assert_eq(eng.render("#if('a' < 'b')yes#else no#end", ctx), " no")

  // 6. Unclosed `#*` block comment consumes to EOF cleanly
  assert_eq(eng.render("hello#* unclosed comment to eof", ctx), "hello")

  // 7. `#set` inside macro updates outer shadowed variable (Velocity 2.4.1 default)
  assert_eq(
    eng.render("#set($v = 1)#macro(m $v)#set($v = 9)#end#m(2)$v", ctx),
    "9",
  )

  // 8. Zero-arg macro without parens, hoisted macro inside `#if`, and literal undefined `#nosuch()` / `#IF(true)`
  assert_eq(
    eng.render(
      "#hello|#if(false)#macro(hello)HI#end#end|#nosuch()|#IF(true)", ctx,
    ),
    "HI||#nosuch()|#IF(true)",
  )
}
