// Licensed to the Apache Software Foundation (ASF) under one or more
// contributor license agreements.  See the NOTICE file distributed with
// this work for additional information regarding copyright ownership.
// The ASF licenses this file to You under the Apache License, Version 2.0
// (the "License"); you may not use this file except in compliance with
// the License.  You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//
// Upstream Attribution (Apache Velocity NOTICE):
//   Apache Velocity
//   Copyright (C) 2000-2007 The Apache Software Foundation
//   This product includes software developed at
//   The Apache Software Foundation (http://www.apache.org/).
//
// The `.vm` templates and `.cmp` expected outputs embedded in this test file
// are copied unmodified from Apache Velocity Engine
// (https://github.com/apache/velocity-engine, path
// `velocity-engine-core/src/test/resources/templates/`). See `NOTICE` and
// `testdata/upstream/NOTICE` for full attribution details.

///|
/// Byte-for-byte conformance tests against 13 unmodified upstream Apache
/// Velocity Engine `.vm` / `.cmp` regression fixtures (`testdata/upstream/`).
struct TestProvider {}

///|
impl @value.VtlObject for TestProvider with fn get_property(_self, _p) {
  None
}

///|
impl @value.VtlObject for TestProvider with fn call_method(_self, name, args) {
  match name {
    "concat" => {
      let buf = StringBuilder()
      if args.length() == 1 {
        match args[0] {
          @value.List(xs) =>
            for item in xs {
              buf.write_string(item.to_vtl_string())
              buf.write_char(' ')
            }
          other => buf.write_string(other.to_vtl_string())
        }
      } else {
        for a in args {
          buf.write_string(a.to_vtl_string())
        }
      }
      Some(@value.Str(buf.to_string()))
    }
    "objConcat" => {
      let buf = StringBuilder()
      if args.length() >= 1 {
        match args[0] {
          @value.List(xs) =>
            for item in xs {
              buf.write_string(item.to_vtl_string())
              buf.write_char(' ')
            }
          @value.Range(a, b) => {
            let n = @value.range_len(a, b)
            let mut i = 0L
            while i < n {
              match @value.range_get(a, b, i) {
                Some(v) => {
                  buf.write_string(v.to_string())
                  buf.write_char(' ')
                }
                None => ()
              }
              i = i + 1L
            }
          }
          other => buf.write_string(other.to_vtl_string())
        }
      }
      Some(@value.Str(buf.to_string()))
    }
    _ => None
  }
}

///|
impl @value.VtlObject for TestProvider with fn to_vtl_string(_self) {
  "TestProvider"
}

///|
struct TemplateNum {
  n : Int64
}

///|
impl @value.VtlObject for TemplateNum with fn get_property(self, prop) {
  match prop {
    "AsNumber" | "asNumber" => Some(@value.Int(self.n))
    _ => None
  }
}

///|
impl @value.VtlObject for TemplateNum with fn call_method(self, name, _args) {
  match name {
    "getAsNumber" => Some(@value.Int(self.n))
    _ => None
  }
}

///|
impl @value.VtlObject for TemplateNum with fn to_vtl_string(self) {
  self.n.to_string()
}

///|
impl @value.VtlObject for TemplateNum with fn as_number(self) {
  Some(@value.Int(self.n))
}

///|
test "upstream conformance: range.vm == range.cmp" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  let actual = eng.render(
    "#*\n\n@test range.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression \ntest doesn't fail incorrectly.\n\nTests the range operator [n..m]\n\n*#\n[1..5]\n#foreach($i in [1..5]) $i #end\n\n-----\n[0..0]\n#foreach($i in [0..0]) $i #end\n\n-----\n[-4..-5]\n#foreach($i in [-4..-5]) $i #end\n\n-----\n[ 1 .. 5 ]\n#foreach($i in [ 1 .. 5 ]) $i #end\n\n-----\n[5..1]\n#foreach($i in [5..1]) $i #end\n\n-----\n[-5..5]\n#foreach($i in [-5..5]) $i #end\n\n-----\n[5..-5]\n#foreach($i in [5..-5]) $i #end\n\n-----\n#set($a = 1)\n#set($b = 5)\nrefs \\$a=$a \\$b=$b [\\$a..\\$b]\n#foreach($i in [$a..$b]) $i #end\n\n-----\n#set($a = 1)\n#set($b = \"5\")\nrefs \\$a=$a \\$b=\"$b\" [\\$a..\"\\$b\"]\n#foreach($i in [$a..$b]) $i #end\n\n-----\n[\\$a.. 7]\n#foreach($i in [$a.. 7]) $i #end\n\n-----\n[-7 ..\\$a]\n#foreach($i in [-7 ..$a]) $i #end\n\n-----\n[ -7 ..\\$a]\n#foreach($i in[ -7 ..$a]) $i #end\n\n------\n#set($foo = [0..5])\nsetting in \\$foo -> [0..5] :\n#foreach($i in $foo )$i #end\n\n----\n\nNow some use-case examples.  Suppose we want a table to have 10 rows\n\n#set($arr = [\"a\",\"b\",\"c\"])\n\n<table>\n#foreach($i in $arr)\n<tr><td>$i</td></tr>\n#end\n#foreach($i in [4..10])\n<tr><td>&nbsp;</td></tr>\n#end\n</table>\n\n----\nWide loop should not OOM\n#foreach($i in [0..67000000])\n#if($i == 100)\nthat's enough\n#break\n#end\n#end\n\n=done=\n",
    ctx,
  )
  assert_eq(
    actual, "\n[1..5]\n 1  2  3  4  5 \n-----\n[0..0]\n 0 \n-----\n[-4..-5]\n -4  -5 \n-----\n[ 1 .. 5 ]\n 1  2  3  4  5 \n-----\n[5..1]\n 5  4  3  2  1 \n-----\n[-5..5]\n -5  -4  -3  -2  -1  0  1  2  3  4  5 \n-----\n[5..-5]\n 5  4  3  2  1  0  -1  -2  -3  -4  -5 \n-----\nrefs $a=1 $b=5 [$a..$b]\n 1  2  3  4  5 \n-----\nrefs $a=1 $b=\"5\" [$a..\"$b\"]\n 1  2  3  4  5 \n-----\n[$a.. 7]\n 1  2  3  4  5  6  7 \n-----\n[-7 ..$a]\n -7  -6  -5  -4  -3  -2  -1  0  1 \n-----\n[ -7 ..$a]\n -7  -6  -5  -4  -3  -2  -1  0  1 \n------\nsetting in $foo -> [0..5] :\n0 1 2 3 4 5 \n----\n\nNow some use-case examples.  Suppose we want a table to have 10 rows\n\n\n<table>\n<tr><td>a</td></tr>\n<tr><td>b</td></tr>\n<tr><td>c</td></tr>\n<tr><td>&nbsp;</td></tr>\n<tr><td>&nbsp;</td></tr>\n<tr><td>&nbsp;</td></tr>\n<tr><td>&nbsp;</td></tr>\n<tr><td>&nbsp;</td></tr>\n<tr><td>&nbsp;</td></tr>\n<tr><td>&nbsp;</td></tr>\n</table>\n\n----\nWide loop should not OOM\nthat's enough\n\n=done=\n",
  )
}

///|
test "upstream conformance: comment.vm == comment.cmp" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  let actual = eng.render(
    "#*\n\n@test comment.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression\ntest doesn't fail incorrectly.\n\n*#\n\n## this is a single line comment\n\n#*\n\nthis is a multi line comment\n\n#if (\n\n*#\n\n#**\n\n@author jason van zyl\n\n*#\n\nthis is some text.\n\nThe following is a 'Christoph Comment' ;)\n##  ##\nfoo\n\nWe can now comment after the inline set :\n\n#set( $foo = 1 ) ## and this is a set statement\n\n\n## here is a Nathan Bubna bug :\n\n$bar##\n#set($foo = 'foo!' )\n$foo\n\n\n##  here's one reported by Daniel Dekany\n\n$##\nthere is a dollar before me\n\n\nTest of multiline/singleline combo\n## fix for bug 7697\n\n#*\n    multiline\n\n    ## embedded singline comment\n\n    stuff\n\n*#\n\nwith some closing text\n\n##test\n\n\nTest for Velocity-783:\n\n#set( $map = { 'foo' : 'bar' })\n$map.size()## ok\n$map.foo## not ok before bugfix\n$map.foo ## ok with a space behind\n${map.foo}## ok with curly braces\n$map## ok\nschmoo## ok\n\n",
    ctx,
  )
  assert_eq(
    actual, "\n\n\n\n\n\n\nthis is some text.\n\nThe following is a 'Christoph Comment' ;)\nfoo\n\nWe can now comment after the inline set :\n\n \n\n\n$barfoo!\n\n\n\n$there is a dollar before me\n\n\nTest of multiline/singleline combo\n\n\n\nwith some closing text\n\n\n\nTest for Velocity-783:\n\n1barbar bar{foo=bar}schmoo\n",
  )
}

///|
test "upstream conformance: escape2.vm == escape2.cmp" {
  let eng = @eval.Engine::new(config={
    ..@eval.EngineConfig::default(),
    space_gobbling: @parser.SpaceGobbling::Bc,
  })
  let ctx = @value.Context::new()
  ctx.set(
    "stringarray",
    @value.List([@value.Str("first element"), @value.Str("second element")]),
  )
  let loader : @eval.TemplateLoader = fn(name) {
    if name == "test.txt" {
      Some("--text--")
    } else {
      None
    }
  }
  let actual = eng.render(
    "#*\n@test escape2.vm\n\nMore interesting cases...\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression\ntest doesn't fail incorrectly.\n\n*#\n--- Schmoo ---\n\nThese are not in the context, so they should render as they are here (schmoo).\n$foo\n\\$foo\n\\\\$foo\n\n\\#woogie\n\\\\#woogie\n\\\\\\#woogie\n\nNow put $foo in the context :\n#set($foo = \"bar\")\n\\$foo = $foo\n\\\\\\$foo =\\\\$foo\n\\\\\\\\\\$foo =\\\\\\\\$foo\n\nAs we increase the number of \\'s, we alternate renderings :\n$foo\n\\$foo\n\\\\$foo\n\\\\\\$foo\n\\\\\\\\$foo\n\n--- Pluggable Directives ----\n\nWe are doing an \\#include(\"test.txt\"), starting with 0 '\\' preceeding :\n\n#include(\"test.txt\")\n\\#include(\"test.txt\")\n\\\\#include(\"test.txt\")\n\\\\\\#include(\"test.txt\")\n\\\\\\\\#include(\"test.txt\")\n\nNow, foreach is a PD.  Escape the first one, and then not the second so it\nrenders.  The third and fourth examples show the single 'unpleasantry' about this.  The \\\nis only an escape when 'touching' VTL, otherwise, it's just schmoo.\n\n\\#foreach(\n\n\\\\#foreach($a in $stringarray) $a \\\\#end\n\n\\\\#foreach($a in $stringarray) $a \\ \\\\#end\n\n\\\\#foreach($a in $stringarray)$a\\ \\\\#end\n\n\n--- Control Structures ----\n\nFirst should be escaped...\n\\#if(true) hi \\#end\n\nThis isn't.  Note then that it has to render the \\\\ as a \\ because it's stuck to the VTL\n\n\\\\#if(true) hi \\\\#end\n\n\\\\#if(true) hi #end\n\nAnd so forth...\n\\\\\\#if(true) hi \\\\\\#end\n\n\\\\\\\\#if(true) hi \\\\\\\\#end\n\nAnd more...\n\n\\#if(true)\n\thi\n\\#else\n\tthere\n\\#end\n\n\\\\#if(true)\n\thi\n\\\\#else\n\tthere\n\\\\#end\n\n\\\\\\#if(true)\n\thi\n\\\\\\#else\n\tthere\n\\\\\\#end\n\n\\\\#if(false)\n\thi\n\\\\#elseif(true)\n\tthere\n\\\\#end\n\n\\\\\\#if(false)\n\thi\n\\\\\\#elseif(true)\n\tthere\n\\\\\\#end\n\n## testing combinations like #$foo\n\n#$foo1\n\\#$foo1\n#${foo1}\n\\#$${foo1}\n#set($foo1 = \"C0C0C0\")\n#$foo1\n\\#$foo1\n#${foo1}\n\\#$${foo1}\n#\\$${foo1}\n\n## and wacky stuff that are not references, but\n## because of the MORE tokens, get screwed up\n\n$(QUERY_STRING{forumid})\n\\$(QUERY_STRING{forumid})\n\\\\$(QUERY_STRING{forumid})\n\n##\n##  and just slashes....\n##\n\n\\\n\\\\\n\\\\\\\n\\\\\\\\\n\\\\\\\\\\\n\\\\\\\\\\\\\n\\\\\\\\\\\\\\\n\\\\\\\\\\\\\\\\\n",
    ctx,
    loader~,
  )
  assert_eq(
    actual, "\n--- Schmoo ---\n\nThese are not in the context, so they should render as they are here (schmoo).\n$foo\n\\$foo\n\\\\$foo\n\n\\#woogie\n\\\\#woogie\n\\\\\\#woogie\n\nNow put $foo in the context :\n$foo = bar\n\\$foo =\\bar\n\\\\$foo =\\\\bar\n\nAs we increase the number of \\'s, we alternate renderings :\nbar\n$foo\n\\bar\n\\$foo\n\\\\bar\n\n--- Pluggable Directives ----\n\nWe are doing an #include(\"test.txt\"), starting with 0 '\\' preceeding :\n\n--text--\n#include(\"test.txt\")\n\\--text--\n\\#include(\"test.txt\")\n\\\\--text--\n\nNow, foreach is a PD.  Escape the first one, and then not the second so it\nrenders.  The third and fourth examples show the single 'unpleasantry' about this.  The \\\nis only an escape when 'touching' VTL, otherwise, it's just schmoo.\n\n#foreach(\n\n\\ first element \\ second element \\\n\\ first element \\ \\ second element \\ \\\n\\first element\\ \\second element\\ \\\n\n--- Control Structures ----\n\nFirst should be escaped...\n#if(true) hi #end\n\nThis isn't.  Note then that it has to render the \\\\ as a \\ because it's stuck to the VTL\n\n\\ hi \\\n\\ hi \nAnd so forth...\n\\#if(true) hi \\#end\n\n\\\\ hi \\\\\nAnd more...\n\n#if(true)\n\thi\n#else\n\tthere\n#end\n\n\\\thi\n\\\n\\#if(true)\n\thi\n\\#else\n\tthere\n\\#end\n\n\\\tthere\n\\\n\\#if(false)\n\thi\n\\#elseif(true)\n\tthere\n\\#end\n\n\n#$foo1\n\\#$foo1\n#${foo1}\n\\#$${foo1}\n#C0C0C0\n\\#C0C0C0\n#C0C0C0\n\\#$C0C0C0\n#\\$C0C0C0\n\n\n$(QUERY_STRING{forumid})\n\\$(QUERY_STRING{forumid})\n\\\\$(QUERY_STRING{forumid})\n\n\n\\\n\\\\\n\\\\\\\n\\\\\\\\\n\\\\\\\\\\\n\\\\\\\\\\\\\n\\\\\\\\\\\\\\\n\\\\\\\\\\\\\\\\\n",
  )
}

///|
test "upstream conformance: interpolation.vm == interpolation.cmp" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  ctx.set("provider", @value.Object(TestProvider::{ }))
  let actual = eng.render(
    "#*\n\n@test interpolation.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression\ntest doesn't fail incorrectly.\n\n*#\n\nStart with simple string interpolation :\n\n#set($name = \"jason\")\n$provider.concat(\"it will cost you $10.00\", \"\")\n\n#set($image = \"dog\")\n$provider.concat(\"${image}.jpg\", \"\")\n\n#set($foo_bar = \"foobar\")\n$provider.concat(\"${foo_bar}.jpg\", \"\")\n\n#set($foo__bar = \"foobar\")\n$provider.concat(\"${foo__bar}.jpg\", \"\")\n\n#set($one = 1)\n#set($two = 2)\n#set($three = 3)\n$provider.concat(\"${one}${two}${three}\", \"\")\n$provider.concat(\"$one $two $three\", \"\")\n\nHow about a directive?  Sure :\n\n#set($arr = [\"a\",\"b\",\"c\"])\n#set($foo = \"#foreach($a in $arr) >$a< #end\")\n\n$foo\n\nFor our next trick, lets interpolate a.... VelociMacro!\n\n#macro( interpfoo )\n  Hi, I'm a VM!\n#end\n\n#set($ivm = \"#interpfoo()\")\n\n$ivm\n\nAnd now, for something completely different :\n\n#set($code = \"#if(false) True #else False #end\")\n\n$code\n\nNow, non interpolated stringlits :\n\n#set($a = \"$code\")\n#set($b = '$code')\n#set($c = '$!$\\!code')\n\n$a\n$b\n$c\n\nNow, check comments within strings.  double quotes they should be removed.\nSingle quotes, they should be kept literal.\n\n#set($c1 = \"test##test\")\n#set($c2 = \"test ##test\")\n#set($c3 = \"##test\")\n#set($c4 = \"test#* hello *#test\")\n#set($c5 = 'test##test')\n#set($c6 = 'test#* hello *#test')\n\n$c1\n$c2\n$c3\n$c4\n$c5\n$c6\n\n-- end --\n",
    ctx,
  )
  assert_eq(
    actual, "\n\nStart with simple string interpolation :\n\nit will cost you $10.00\n\ndog.jpg\n\nfoobar.jpg\n\nfoobar.jpg\n\n123\n1 2 3\n\nHow about a directive?  Sure :\n\n\n >a<  >b<  >c< \n\nFor our next trick, lets interpolate a.... VelociMacro!\n\n\n\n  Hi, I'm a VM!\n\n\nAnd now, for something completely different :\n\n\n False \n\nNow, non interpolated stringlits :\n\n\n False \n$code\n$!$\\!code\n\nNow, check comments within strings.  double quotes they should be removed.\nSingle quotes, they should be kept literal.\n\n\ntest\ntest \n\ntesttest\ntest##test\ntest#* hello *#test\n\n-- end --\n",
  )
}

///|
test "upstream conformance: logical.vm == logical.cmp" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  ctx.set("templatenumber1", @value.Object({ n: 1000L, }))
  ctx.set("name", @value.Str("jason"))
  ctx.set("name2", @value.Str("jason"))
  ctx.set("name3", @value.Str("other"))
  let actual = eng.render(
    "#*\n\n@test logical.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression\ntest doesn't fail incorrectly.\n\n*#\n\n#set($foo = 5)\n\n#if ($foo > 1)\n    \\$foo is greater then 1\n#end\n\n#if ($foo < 10)\n    \\$foo is less than 10\n#end\n\n#if ($foo >= 5)\n    \\$foo is great than or equal to 5\n#end\n\n#if ($foo <= 5)\n    \\$foo is less than or equal to 5\n#end\n\n#set($foo = false)\n\n#if (!($foo == true))\n    foo is false\n#end\n\n--\n\n#set ($foo = 49/2)\n#set ($bar = 10)\n#if ($foo > $bar)\n    \\$foo is greater than \\$bar\n#end\n\n#if ($foo >= $bar)\n    \\$foo is greater than or equal to \\$bar\n#end\n\n#if ($bar < $foo)\n    \\$bar is less than \\$foo\n#end\n\n#if ($bar <= $foo)\n    \\$bar is less than or equal to \\$foo\n#end\n\n--\n\n#set ($foo = 49/2)\n#set ($bar = 10)\n#if ($foo > $bar)\n    \\$foo is greater than \\$bar\n#end\n\n#if ($foo >= $bar)\n    \\$foo is greater than or equal to \\$bar\n#end\n\n#if ($bar < $foo)\n    \\$bar is less than \\$foo\n#end\n\n#if ($bar <= $foo)\n    \\$bar is less than or equal to \\$foo\n#end\n\n--\n\n#set ($foo = 3)\n#set ($bar = 4)\n#if ($foo == $foo)\n    \\$foo is equal to \\$foo\n#end\n\n#if ($foo != $bar)\n    \\$foo is not equal to \\$bar\n#end\n\n--\n\n#set ($foo = 888)\n#set ($bar = 1111)\n#set ($abc = $templatenumber1.AsNumber)\n#if ($templatenumber1 > $foo)\n    \\$templatenumber1 is greater than \\$foo\n#end\n\n#if ($templatenumber1 >= $foo)\n    \\$templatenumber1 is greater than or equal to \\$foo\n#end\n\n#if ($foo < $templatenumber1)\n    \\$foo is less than \\$templatenumber1\n#end\n\n#if ($foo <= $templatenumber1)\n    \\$foo is less than or equal to \\$templatenumber1\n#end\n\n--\n\n#if ($bar > $templatenumber1)\n    \\$bar is greater than \\$templatenumber1\n#end\n\n#if ($bar >= $templatenumber1)\n    \\$bar is greater than or equal to \\$templatenumber1\n#end\n\n#if ($templatenumber1 < $bar)\n    \\$templatenumber1 is less than \\$bar\n#end\n\n#if ($templatenumber1 <= $bar)\n    \\$templatenumber1 is less than or equal to \\$bar\n#end\n\n--\n\n#if ($abc == $templatenumber1)\n    \\$abc is equal to \\$templatenumber1\n#end\n\n#if ($templatenumber1 == $abc)\n    \\$templatenumber1 is equal to \\$abc\n#end\n\n#if ($bar != $templatenumber1)\n    \\$bar is not equal to \\$templatenumber1\n#end\n\n#if ($templatenumber1 != $bar)\n    \\$templatenumber1 is not equal to \\$bar\n#end\n\n--\n#set($t = true)\n#set($f = false)\n\nLogical OR :\n\n#if($t || $f)\n right\n#else\n wrong\n#end\n\n#if( !($f || $t) )\n wrong\n#else\n right\n#end\n\n#if( $null || $t )\n right\n#else\n wrong\n#end\n\n#if( $t || $null )\n right\n#else\n wrong\n#end\n\n#if( $f || $null)\n wrong\n#else\n right\n#end\n\n#if( $null || $null )\n wrong\n#else\n right\n#end\n\nLogical AND :\n\n#if( $t && $t)\n right\n#else\n wrong\n#end\n\n#if( $f && $f )\n wrong\n#else\n right\n#end\n\n#if( !($f && $f) )\n right\n#else\n wrong\n#end\n\n#if( $t && $f )\n wrong\n#else\n right\n#end\n\n#if( $t && $null )\n wrong\n#else\n right\n#end\n\n#if( $null && $t )\n wrong\n#else\n right\n#end\n\n#if( $f && $null )\n wrong\n#else\n right\n#end\n\n#if( !($null && $null) )\n right\n#else\n wrong\n#end\n\n----------\nequivalence\n-----------\n\n#set($int = 1)\n#set($str = \"str\")\n#set($bool = true)\n\n#if( $int == $str)\nwrong\n#else\nright\n#end\n\n#if( $int == 1 )\nright\n#else\nwrong\n#end\n\n#if ( $int == 2 )\nwrong\n#else\nright\n#end\n\n#if( $str == 2 )\nwrong\n#else\nright\n#end\n\n#if( $str == \"str\")\nright\n#else\nwrong\n#end\n\n#if( $str == $nonexistantreference )\nwrong\n#else\nright\n#end\n\n#if( $str == $bool )\nwrong\n#else\nright\n#end\n\n#if ($bool == true )\nright\n#else\nwrong\n#end\n\n#if( $bool == false )\nwrong\n#else\nright\n#end\n\n-----------\ncomparisons\n-----------\n#set($int = 1)\n#set($str = \"str\")\n#set($bool = true)\n\n#if( $int > 0 )\nright\n#else\nwrong\n#end\n\n#if( $str > 0 )\nwrong\n#else\nright\n#end\n\n#if( $nonexistant > 0 )\nwrong\n#else\nright\n#end\n\n#if( $int >= 0 )\nright\n#else\nwrong\n#end\n\n#if( $str >= 0 )\nwrong\n#else\nright\n#end\n\n#if( $nonexistant >= 0 )\nwrong\n#else\nright\n#end\n\n#if( $int < 10 )\nright\n#else\nwrong\n#end\n\n#if( $str < 10 )\nwrong\n#else\nright\n#end\n\n#if( $nonexistant < 10 )\nwrong\n#else\nright\n#end\n\n#if( $int <= 10 )\nright\n#else\nwrong\n#end\n\n#if( $str <= 10 )\nwrong\n#else\nright\n#end\n\n#if( $nonexistant <= 10 )\nwrong\n#else\nright\n#end\n\n----------------------\ngoofy but legal stuff\n----------------------\n#set($lala = ( false || true ) )\nShould equal true : $lala\n\n#set($fofo = ( true && true ) )\nShould equal true : $fofo\n\n#set($fofo = ( true && ( false || true ) ) )\nShould equal true : $fofo\n\n#set($fofo = ( ($t || $f) && $t))\nShould equal true : $fofo\n\n----------------------\nCompare String and StringBuffer\n----------------------\n#set($compClass = ($name == $name2))\nThis should be true: $compClass\n\n#set($compClass2 = ($name == $name3))\nThis should be false: $compClass2\n\n#set($compClass3 = ($name != $name3))\nThis should be true: $compClass3\n\n#set($x = !true)\n\n#if($x == false)\nright\n#else\nwrong\n#end\n\n#set($y = !$x)\n\n#if($y == true)\nright\n#else\nwrong\n#end\n\nTest to see if we can do logical assignment from any expression\n\n#set($val = (3 == 3))\n#if($val == true)\nright\n#else\nwrong\n#end\n\n#set($val = (1 < 2))\n#if( $val == true)\nright\n#else\nwrong\n#end\n\n\n#set($val = (1 <= 2))\n#if( $val == true)\nright\n#else\nwrong\n#end\n\n\n#set($val = (7 > 2))\n#if( $val == true)\nright\n#else\nwrong\n#end\n\n#set($val = (7 >= 2))\n#if( $val == true)\nright\n#else\nwrong\n#end\n\n#set($val = ( 1 != 2))\n#if( $val == true)\nright\n#else\nwrong\n#end\n\n## check empty if statement is ok\n#if( true )#end\n",
    ctx,
  )
  assert_eq(
    actual, "\n\n\n    $foo is greater then 1\n\n    $foo is less than 10\n\n    $foo is great than or equal to 5\n\n    $foo is less than or equal to 5\n\n\n    foo is false\n\n--\n\n    $foo is greater than $bar\n\n    $foo is greater than or equal to $bar\n\n    $bar is less than $foo\n\n    $bar is less than or equal to $foo\n\n--\n\n    $foo is greater than $bar\n\n    $foo is greater than or equal to $bar\n\n    $bar is less than $foo\n\n    $bar is less than or equal to $foo\n\n--\n\n    $foo is equal to $foo\n\n    $foo is not equal to $bar\n\n--\n\n    $templatenumber1 is greater than $foo\n\n    $templatenumber1 is greater than or equal to $foo\n\n    $foo is less than $templatenumber1\n\n    $foo is less than or equal to $templatenumber1\n\n--\n\n    $bar is greater than $templatenumber1\n\n    $bar is greater than or equal to $templatenumber1\n\n    $templatenumber1 is less than $bar\n\n    $templatenumber1 is less than or equal to $bar\n\n--\n\n    $abc is equal to $templatenumber1\n\n    $templatenumber1 is equal to $abc\n\n    $bar is not equal to $templatenumber1\n\n    $templatenumber1 is not equal to $bar\n\n--\n\nLogical OR :\n\n right\n\n right\n\n right\n\n right\n\n right\n\n right\n\nLogical AND :\n\n right\n\n right\n\n right\n\n right\n\n right\n\n right\n\n right\n\n right\n\n----------\nequivalence\n-----------\n\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\n-----------\ncomparisons\n-----------\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\nright\n\n----------------------\ngoofy but legal stuff\n----------------------\nShould equal true : true\n\nShould equal true : true\n\nShould equal true : true\n\nShould equal true : true\n\n----------------------\nCompare String and StringBuffer\n----------------------\nThis should be true: true\n\nThis should be false: false\n\nThis should be true: true\n\n\nright\n\n\nright\n\nTest to see if we can do logical assignment from any expression\n\nright\n\nright\n\n\nright\n\n\nright\n\nright\n\nright\n\n",
  )
}

///|
test "upstream conformance: foreach-variable.vm == foreach-variable.cmp" {
  let eng = @eval.Engine::new(config={
    ..@eval.EngineConfig::default(),
    space_gobbling: @parser.SpaceGobbling::Bc,
  })
  let ctx = @value.Context::new()
  ctx.set(
    "list",
    @value.List([
      @value.Str("ArrayList element 1"),
      @value.Str("ArrayList element 2"),
      @value.Str("ArrayList element 3"),
      @value.Str("ArrayList element 4"),
    ]),
  )
  let actual = eng.render(
    "#*\n\n@test foreach-variable.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression \ntest doesn't fail incorrectly.\n\n*#\n\nForeach with a variable.\n\n#foreach ($element in $list)\n    This is $element.\n    $foreach.count\n#end\n\n#foreach ($element in $list)\n    -- inner foreach --\n    #foreach ($element in $list)\n        This is $element.\n        $foreach.count\n    #end\n    -- inner foreach --\n\n    -- outer foreach --\n    This is $element.\n    $foreach.count\n    -- outer foreach --\n#end\n\n#foreach(${item} in ${list})\n$item ${item}\n#end\n\n#foreach(${item} in $list)\n$item ${item}\n#end\n\n#foreach($item in ${list})\n$item ${item}\n#end\n\n",
    ctx,
  )
  assert_eq(
    actual, "\n\nForeach with a variable.\n\n    This is ArrayList element 1.\n    1\n    This is ArrayList element 2.\n    2\n    This is ArrayList element 3.\n    3\n    This is ArrayList element 4.\n    4\n\n    -- inner foreach --\n            This is ArrayList element 1.\n        1\n            This is ArrayList element 2.\n        2\n            This is ArrayList element 3.\n        3\n            This is ArrayList element 4.\n        4\n        -- inner foreach --\n\n    -- outer foreach --\n    This is ArrayList element 1.\n    1\n    -- outer foreach --\n    -- inner foreach --\n            This is ArrayList element 1.\n        1\n            This is ArrayList element 2.\n        2\n            This is ArrayList element 3.\n        3\n            This is ArrayList element 4.\n        4\n        -- inner foreach --\n\n    -- outer foreach --\n    This is ArrayList element 2.\n    2\n    -- outer foreach --\n    -- inner foreach --\n            This is ArrayList element 1.\n        1\n            This is ArrayList element 2.\n        2\n            This is ArrayList element 3.\n        3\n            This is ArrayList element 4.\n        4\n        -- inner foreach --\n\n    -- outer foreach --\n    This is ArrayList element 3.\n    3\n    -- outer foreach --\n    -- inner foreach --\n            This is ArrayList element 1.\n        1\n            This is ArrayList element 2.\n        2\n            This is ArrayList element 3.\n        3\n            This is ArrayList element 4.\n        4\n        -- inner foreach --\n\n    -- outer foreach --\n    This is ArrayList element 4.\n    4\n    -- outer foreach --\n\nArrayList element 1 ArrayList element 1\nArrayList element 2 ArrayList element 2\nArrayList element 3 ArrayList element 3\nArrayList element 4 ArrayList element 4\n\nArrayList element 1 ArrayList element 1\nArrayList element 2 ArrayList element 2\nArrayList element 3 ArrayList element 3\nArrayList element 4 ArrayList element 4\n\nArrayList element 1 ArrayList element 1\nArrayList element 2 ArrayList element 2\nArrayList element 3 ArrayList element 3\nArrayList element 4 ArrayList element 4\n\n",
  )
}

///|
test "upstream conformance: arithmetic.vm == arithmetic.cmp" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  let actual = eng.render(
    "#**\n\n@test arithmetic.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression \ntest doesn't fail incorrectly.\n\n*#\n\n#set($foo = 5)\n#set($foo = $foo + 1)\n$foo\n\n#set($foo = $foo - 1)\n$foo\n\n#set($foo = $foo * 2)\n$foo\n\n#set($foo = $foo / 2)\n$foo\n\nCheck the decimal literals\n#set($bar = 4.5e3)\n$bar\n\n#set($bar = 4.5e+3)\n$bar\n\n#set($bar = 4.5e-3)\n$bar\n\n#set($bar = 4.5e055)\n$bar\n\n#set($bar = 4.5)\n$bar\n\n#set($bar = $bar + 1)\n$bar\n\n#set($tbar = $bar * 2)\n$tbar\n\nCheck that the system can handle integers greater than Integer.MAX_INT\n#set($baba = 100000000000)\n$baba\n\n#set($baba = $baba + 1)\n$baba\n\n#set ($foo = $foo / 2)\n$foo\n\n## now lets try some string concatenation\n\n#set($stringy = \"This is a very long string\"\n + \" that we are breaking up into multiple\"\n + \" lines for testing.\"\n)\n$stringy\n\n#set($stringy = \"This is a string. The number 2 = \" + 2)\n$stringy\n\n#set($three = 3)\n#set($stringy = \"This is a string.\"\n+ \" The value = \" \n+ $three\n)\n$stringy\n",
    ctx,
  )
  assert_eq(
    actual, "\n\n6\n\n5\n\n10\n\n5\n\nCheck the decimal literals\n4500.0\n\n4500.0\n\n0.0045\n\n4.5E55\n\n4.5\n\n5.5\n\n11.0\n\nCheck that the system can handle integers greater than Integer.MAX_INT\n100000000000\n\n100000000001\n\n2\n\n\nThis is a very long string that we are breaking up into multiple lines for testing.\n\nThis is a string. The number 2 = 2\n\nThis is a string. The value = 3\n",
  )
}

///|
test "upstream conformance: map.vm == map.cmp" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  ctx.set(
    "hashtable",
    @value.Map(Map([("Bar", @value.Str("this is from a hashtable!"))])),
  )
  ctx.set("hashmap", @value.Map(Map([])))
  let actual = eng.render(
    "#*\n\n@test map.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression \ntest doesn't fail incorrectly.\n\n*#\n\n## This is a valid Map and Bar is a valid\n## element.\n\n$hashtable.Bar\n\n## test the new Map support\n\n#set( $hashtable.Foo = \"foovalue\")\n$hashtable.get(\"Foo\")\n$hashtable.Foo\n\n#set( $hashmap.Foo = \"foovalue\")\n$hashmap.Foo\n$hashmap.get(\"Foo\")\n\n\n##\n##  test the support for the Map creation syntax\n##\n#set($key = 'key')\n#set($value = 'value')\n\n#set($mymap = { \"a\" : \"aval\", \"bar\" : \"booboo\", 'b' : 'bval', 1 : 2, $key :  $value, 'hash' : $hashmap } )\n$mymap.put(\"bar\", { \"aa\" : \"aaa\" })\n$mymap.a\n$mymap.get(\"a\")\n$mymap.b\n$mymap.get('b')\n$mymap.get(1)\n$mymap.get($key)\n$mymap.hash.Foo\n$mymap.map.foo\n$mymap.bar\n\n##\n##  test for empty map\n##\n\n#set($emptymap = {})\n$emptymap.size()\n\n#set($emptymap = { })\n$emptymap.size()\n\n##\n##  test for values given with reference\n##\n\n#set($object = \"aa\")\n#set($mapz = {\"a\" : $object, \"b\" : \"bb\" })\n#set($mapx = {\"a\" : \"bb\", \"b\" : $object })\n#set($mapy = {\"key\": $object})\n$mapz.a\n$mapz.b\n$mapx.a\n$mapx.b\n$mapy.key\n",
    ctx,
  )
  assert_eq(
    actual, "\n\n\nthis is from a hashtable!\n\n\nfoovalue\nfoovalue\n\nfoovalue\nfoovalue\n\n\n\nbooboo\naval\naval\nbval\nbval\n2\nvalue\nfoovalue\n$mymap.map.foo\n{aa=aaa}\n\n\n0\n\n0\n\n\naa\nbb\nbb\naa\naa\n",
  )
}

///|
test "upstream conformance: block.vm == block.cmp" {
  let eng = @eval.Engine::new(config={
    ..@eval.EngineConfig::default(),
    space_gobbling: @parser.SpaceGobbling::Bc,
  })
  let ctx = @value.Context::new()
  let actual = eng.render(
    "#*\n\n@test block.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression \ntest doesn't fail incorrectly.\n\n*#\nFirst test : spacing between stuff.  Note that spacing preceeding the directives counts!\nOne blank line follows\n\n#set($foo = false)\n#if ($foo)\n    this is true\n#elseif ($bar)\n    this is false\n#elseif (true)\n    this should be followed by two blank lines\n#end\n\n\n#if (true)\n    this is the if statement. (followed by two blank lines)\n\n    #if (true)\n    \n        this is great (followed by a blank line, 4 spaces on a line,and 2 more, yes there should be one after the 4 spaces)\n\n    #elseif (false)\n        this is also great.\n    #end\n\n#elseif (true)\n    this is the first elseif.\n#elseif (false)\n    this is the second elseif.\n#else\n    this is the else statement\n#end\n\n-- Second Test : no spacing between anything (1 blank line follows)\n\n#set($foo = false)\n#if ($foo)\n    this is true\n#elseif ($bar)\n    this is false\n#elseif (true)\n    this\n#end\n#if (true)\n    this is the if statement.\n    #if (true)\n        this is great (line w/ 4 spaces follows (from in front of the \\#end) + another blank line)\n    #elseif (false)\n        this is also great.\n    #end\n#elseif (true)\n    this is the first elseif.\n#elseif (false)\n    this is the second elseif.\n#else\n    this is the else statement\n#end\n\n------------\n#if(false)\nFalse\n#else\nTrue\n#end\n-----------\n\n-- Third Test : tight tight tight.\n-- one blank line follows\n\nblargh #if(true)This follows blargh#end\n\nblargh#if(true)This immedately follows blargh with a following newline\n#end\n\n-- Fourth Test : different kind of tight. blank line follows\n\nblargh\n#if(true)\nblargh2\n#end\nblargh3\n",
    ctx,
  )
  assert_eq(
    actual, "\nFirst test : spacing between stuff.  Note that spacing preceeding the directives counts!\nOne blank line follows\n\n    this should be followed by two blank lines\n\n\n    this is the if statement. (followed by two blank lines)\n\n        \n        this is great (followed by a blank line, 4 spaces on a line,and 2 more, yes there should be one after the 4 spaces)\n\n    \n\n-- Second Test : no spacing between anything (1 blank line follows)\n\n    this\n    this is the if statement.\n            this is great (line w/ 4 spaces follows (from in front of the #end) + another blank line)\n    \n------------\nTrue\n-----------\n\n-- Third Test : tight tight tight.\n-- one blank line follows\n\nblargh This follows blargh\nblarghThis immedately follows blargh with a following newline\n\n-- Fourth Test : different kind of tight. blank line follows\n\nblargh\nblargh2\nblargh3\n",
  )
}

///|
test "upstream conformance: foreach-array.vm == foreach-array.cmp" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  ctx.set(
    "stringarray",
    @value.List([@value.Str("first element"), @value.Str("second element")]),
  )
  let actual = eng.render(
    "#*\n\n@test foreach-array.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression \ntest doesn't fail incorrectly.\n\n*#\n\n--Foreach with an array. 2 blank lines follow\n\n##foreach ($element in $provider.Array)\n\n<table>\n#foreach ($element in $stringarray)\n    <tr>\n        <td>This is $element and it is the $foreach.count item</td>\n    </tr>        \n#end\n</table>\n\n--Foreach with a null array.  1 blank line follows\n\n<table>\n#foreach ($element in $woogiefoogie)\n    <tr>\n        <td>This is $element and it is the $foreach.count item</td>\n    </tr>        \n#end\n</table>\n\n-- And when we declare the array in-template :\n\n#set($colors=[\"red\",\"blue\",\"green\"])\nChoose among :\n#foreach( $color in $colors )\n\t$color\n#end\n\n#set($bar= 'bar')\n#set($foo = [ 'a' ])\n#set($foo2 = [ $bar ])\n#set($foo2 = [$bar ])\n#set($foo2 = [ $bar])\n#set($foo2 = [ $bar] )\n#foreach( $i in $foo )\n \\$foo : $i\n#end\n\n#foreach($i in $foo2)\n \\$foo2 : $i\n#end\n\n-- Empty array\n#foreach( $i in [] )\n  really?!\n#else\n  empty\n#end\n\n",
    ctx,
  )
  assert_eq(
    actual, "\n\n--Foreach with an array. 2 blank lines follow\n\n\n<table>\n    <tr>\n        <td>This is first element and it is the 1 item</td>\n    </tr>        \n    <tr>\n        <td>This is second element and it is the 2 item</td>\n    </tr>        \n</table>\n\n--Foreach with a null array.  1 blank line follows\n\n<table>\n</table>\n\n-- And when we declare the array in-template :\n\nChoose among :\n\tred\n\tblue\n\tgreen\n\n $foo : a\n\n $foo2 : bar\n\n-- Empty array\n  empty\n\n",
  )
}

///|
test "upstream conformance: ifstatement.vm == ifstatement.cmp" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  let actual = eng.render(
    "#*\n\n@test ifstatement.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression \ntest doesn't fail incorrectly.\n\n*#\n\n#set($foo = \"woogie\" )\n\nstart :\n\n#if($foo)\n right\n#end\n\n#if(!$foo)\n  wrong\n#else\n  right\n#end\n\n#if( !$foo )\n  wrong\n#else\n  right\n#end\n\n#if( ! $foo )\n  wrong\n#else\n  right\n#end\n\n#if( ! ! $foo )\n  right\n#end\n\n\n#if($bar)\n wrong\n#else\n right\n#end\n\n#if($bar)\n wrong\n#elseif( $foo )\n right\n#end\n\n#if( $bar )\n wrong\n#elseif( $floogie )\n wrong\n#elseif( $woppie )\n wrong\n#else\n right\n#end\n\n#if(!$bar)\n  right\n#end\n\n#if( !$bar)\n  right\n#end\n\n#if( !!$bar)\n wrong\n#else\n right\n#end\n\ndone\n",
    ctx,
  )
  assert_eq(
    actual, "\n\n\nstart :\n\n right\n\n  right\n\n  right\n\n  right\n\n  right\n\n\n right\n\n right\n\n right\n\n  right\n\n  right\n\n right\n\ndone\n",
  )
}

///|
test "upstream conformance: quotes.vm == quotes.cmp" {
  let eng = @eval.Engine::new()
  let ctx = @value.Context::new()
  ctx.set("name", @value.Str("jason"))
  ctx.set(
    "hashtable",
    @value.Map(Map([("Bar", @value.Str("this is from a hashtable!"))])),
  )
  let actual = eng.render(
    "#*\n\n@test quotes.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression \ntest doesn't fail incorrectly.\n\n*#\n\n#set($this = \"that\")\n\n#if (true)\n    \"what is $this\"\n#end\n\n<input type=\"checkbox\" name=\"$name\" #if($checked)checked=\"1\"#end/>\n \n<input type=\"checkbox\" name=\"$hashtable.Bar\" #if($checked)checked=\"1\"#end/>\n\n",
    ctx,
  )
  assert_eq(
    actual, "\n\n\n    \"what is that\"\n\n<input type=\"checkbox\" name=\"jason\" />\n \n<input type=\"checkbox\" name=\"this is from a hashtable!\" />\n\n",
  )
}

///|
test "upstream conformance: array.vm == array.cmp" {
  let eng = @eval.Engine::new(config={
    ..@eval.EngineConfig::default(),
    space_gobbling: @parser.SpaceGobbling::Bc,
  })
  let ctx = @value.Context::new()
  ctx.set("provider", @value.Object(TestProvider::{ }))
  let actual = eng.render(
    "#*\n\n@test array.vm\n\nThis template is used for Velocity regression testing.\nIf you alter this template make sure you change the\ncorresponding comparison file so that the regression \ntest doesn't fail incorrectly.\n\n*#\n\n#set( $foo = [$this, $that, $woog.Bar, [$this, \"this\"] ])\n\n$provider.concat([\"a\", \"b\", \"c\"])\n\n#set($foo = \"a\")\n$provider.objConcat( [1..2] )\n$provider.objConcat( [\"a\",\"b\"] )\n$provider.objConcat( [1..2 ] )\n$provider.objConcat( [$foo] )\n$provider.objConcat( [ $foo] )\n$provider.objConcat( [$foo ] )\n\n#macro( showme $array )\n #foreach( $i in $array )\n   > $i <#end\n\n#end\n\n#set($woog = \"a\")\n#set($floog = \"b\")\n#showme( [ $woog] )\n#showme( [ $woog,$floog] )\n#showme( [1..2])\n#showme( [1 ..2 ])\n\n##  and more....\n\n$p.m( [ $A.g(1), $title ])\n$pp.messageFormat( [ $Abc.get($sti), $title, $ti, $sti, 'bodytext' ], $subtopicTemplate)\n#set ($args = [ $pp.nQuestions, $pass, $units ] )\n\n## expression in index\n\n#set($arr = [ 0, 1, 2, 3 ])\n#set($index = 1)\n\n$arr[$index + $index * 2]\n",
    ctx,
  )
  assert_eq(
    actual, "\n\n\na b c \n\n1 2 \na b \n1 2 \na \na \na \n\n\n    > a <\n    > a <   > b <\n    > 1 <   > 2 <\n    > 1 <   > 2 <\n\n\n$p.m( [ $A.g(1), $title ])\n$pp.messageFormat( [ $Abc.get($sti), $title, $ti, $sti, 'bodytext' ], $subtopicTemplate)\n\n\n\n3\n",
  )
}
