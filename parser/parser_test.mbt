///|
test "parse all reference forms: shorthand, formal, silent, property, method, index" {
  let tpl = @parser.parse(
    "$a ${b} $!c $!{d} ${!e} $user.name $list[0] $s.substring(1, 3)",
  )
  let refs : Array[@ast.RefExpr] = []
  for node in tpl.nodes {
    match node {
      @ast.RefNode(r, 0) => refs.push(r)
      _ => ()
    }
  }
  assert_eq(refs.length(), 8)
  assert_eq(refs[0].raw, "$a")
  assert_false(refs[0].silent)
  assert_eq(refs[1].raw, "${b}")
  assert_true(refs[1].formal)
  assert_eq(refs[2].raw, "$!c")
  assert_true(refs[2].silent)
  assert_eq(refs[3].raw, "$!{d}")
  assert_true(refs[3].silent && refs[3].formal)
  assert_eq(refs[4].raw, "${!e}")
  assert_true(refs[4].silent && refs[4].formal)
  assert_eq(refs[5].segments, [@ast.Prop("name")])
  assert_eq(refs[6].segments, [@ast.Index(@ast.IntLit(0L))])
  assert_eq(refs[7].segments, [
    @ast.Method("substring", [@ast.IntLit(1L), @ast.IntLit(3L)]),
  ])
}

///|
test "parse #if with and without space, formal directives, and #velocimacro" {
  let t1 = @parser.parse("#if ($a)yes#elseif($b)maybe#else no#end")
  assert_eq(t1.nodes.length(), 1)
  assert_true(t1.nodes[0] is @ast.IfDirective(_, Some(_)))

  let t2 = @parser.parse("#{if}($x)ok#{end}")
  assert_eq(t2.nodes.length(), 1)
  assert_true(t2.nodes[0] is @ast.IfDirective(_, None))

  let t3 = @parser.parse("#velocimacro(greet $who = 'world')hi $who#end")
  assert_eq(t3.nodes.length(), 1)
  assert_true(t3.nodes[0] is @ast.MacroDefDirective("greet", _, _))
}

///|
test "parse expressions: precedence, ranges, lists, maps, word operators" {
  let e1 = @parser.parse_expr_str("1 + 2 * 3 == 7 and !false")
  assert_true(e1 is @ast.Binary(@ast.And, _, @ast.Unary(@ast.Not, _)))

  let e2 = @parser.parse_expr_str("[-5..5]")
  assert_true(
    e2 is @ast.RangeLit(@ast.Unary(@ast.Neg, @ast.IntLit(5L)), @ast.IntLit(5L)),
  )

  let e3 = @parser.parse_expr_str("{\"a\": [1, 2], 'b': true}")
  assert_true(e3 is @ast.MapLit(_))

  let e4 = @parser.parse_expr_str("4.5e3")
  assert_eq(e4, @ast.FloatLit(4500.0))

  let e5 = @parser.parse_expr_str("4.5e-3")
  assert_eq(e5, @ast.FloatLit(0.0045))
}

///|
test "parse negative tests: unclosed directives, comments, refs, and invalid expressions" {
  let bad_templates : Array[String] = [
    "#if($x) missing end", "#foreach($i in [1..3]) missing end", "#macro(foo $a) missing end",
    "#define($blk) missing end", "#@box() missing end", "#* unclosed block comment",
    "#[[ unclosed literal block", "${unclosed_ref", "#set($x = \"unclosed string)",
    "#set($x = 1 + )", "#end", "#else", "#foreach(bad in [1..2])#end",
  ]
  for src in bad_templates {
    let res : Result[@ast.Template, @value.VtlError] = Ok(@parser.parse(src)) catch {
      e => Err(e)
    }
    assert_true(res is Err(_))
  }
}
