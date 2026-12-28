# moon-velocity (`chgttyyr/velocity`)

[![CI](https://github.com/chgttyyr/moon-velocity/actions/workflows/ci.yml/badge.svg)](https://github.com/chgttyyr/moon-velocity/actions/workflows/ci.yml)
[![Playground](https://img.shields.io/badge/Live_Playground-GitHub_Pages-38bdf8)](https://chgttyyr.github.io/moon-velocity/)

Pure, zero-dependency MoonBit implementation of the **Apache Velocity Template Language (VTL)** parser and rendering engine, aligned with the [Apache Velocity Engine 2.4 VTL Reference](https://velocity.apache.org/engine/2.4/vtl-reference.html) and verified byte-for-byte against upstream `.vm` / `.cmp` regression fixtures.

## Scope

### Implemented
- **Comments & Literals**:
  - Single-line comments (`## ...`), multi-line block comments (`#* ... *#` / `#** ... *#`), and unparsed literal blocks (`#[[ ... ]]#`).
- **References**:
  - Shorthand `$foo`, formal `${foo}`, formal alternate/default `${foo|'default'}`, silent `$!foo`, formal silent `$!{foo}`.
  - Chained property lookup (`$foo.bar`), method calls (`$foo.bar(a, b)`), and index access (`$foo[0]`, `$r[-1]`, `$map["k"]`).
  - Default (non-strict) mode renders undefined references **verbatim** (`$foo`) and silent undefined references as `""`; `runtime.strict_mode` (`EngineConfig::strict()`) raises `StrictReferenceError`.
- **Core Directives** (supporting both `#if ($x)` / `#if($x)` and formal `#{if}` syntax):
  - `#set`, `#if / #elseif / #else / #end`, `#foreach` (with `$foreach.count`, `index`, `first`, `last`, `hasNext`, `parent`, `topmost`, plus `#else`), `#break` (including `#break($foreach.parent)` outer-loop break), `#stop` (propagating out of `#parse`/`#evaluate`/`#define`), `#include` (both comma- and space-separated args), `#parse`, `#macro` / `#velocimacro` (including default parameter values, recursive hoisting, and `velocimacro.arguments.strict` toggle), block macros (`#@name(...) ... #end` with `$!bodyContent`), `#define`, and `#evaluate`.
- **Expressions & Data Model**:
  - Arithmetic (`+`, `-`, `*`, `/`, `%`, unary `-`, string concatenation), comparison (`==`, `!=`, `<`, `<=`, `>`, `>=` + `eq`/`ne`/`lt`/`le`/`gt`/`ge`), short-circuit logical (`&&`, `||`, `!` + `and`/`or`/`not`), double-quoted string interpolation vs single-quoted literal strings, lazy O(1) ranges `[a..b]` (ascending & descending, e.g. `[0..67000000]` without OOM), list `[...]` and map `{...}` literals.
  - Explicit MoonBit object interface (`VtlObject` trait exposing `get_property`, `call_method`, `to_vtl_string`, `as_iterable`, `as_number`) plus built-in methods on `Str`, `List`, `Range`, and `Map`.
- **Velocity Backslash Escaping & Whitespace Gobbling**:
  - Context-sensitive backslash escaping aligned with Apache Velocity 2.4.1 & `escape2.vm` (defined references alternate escaping/rendering; silent undefined references pair even backslashes; undefined non-silent references preserve `\$u`/`\\$u` and fold `\\` pairs before odd `>= 3` backslashes; directives escape on odd backslash counts; non-directives remain verbatim).
  - Default `SpaceGobbling::Lines` (Velocity 2.x default), plus `SpaceGobbling::Bc` (Velocity 1.x compatibility), `SpaceGobbling::Structured`, and `SpaceGobbling::None`.
- **Template Loading**:
  - `#include` and `#parse` load external templates through a caller-supplied `TemplateLoader = (String) -> String?` callback, with recursion depth protection.

### Explicitly Out of Scope
- Java reflection-based Uberspect (replaced by the type-safe `VtlObject` trait).
- Database / URL / JVM classpath resource loaders (replaced by the `TemplateLoader` callback).
- Spring framework integration, custom Java directive plugins, and Apache Velocity Tools (`Velocitools`).

## Package Layout

- `value/` (`chgttyyr/velocity/value`): `Value`, `VtlObject` trait, lazy `Range`, built-in methods, `VtlError`, and scoped `Context`.
- `ast/` (`chgttyyr/velocity/ast`): Complete VTL template, directive, reference, and expression AST with source `Pos`.
- `parser/` (`chgttyyr/velocity/parser`): Zero-dependency VTL lexer, recursive-descent parser, and whitespace gobbling (`Lines`, `Bc`, `Structured`, `None`).
- `eval/` (`chgttyyr/velocity/eval`): VTL `Engine`, `EngineConfig`, `$foreach` metadata, lazy `#define` / `$bodyContent` blocks, and strict mode.
- `velocity.mbt` (`chgttyyr/velocity`): Root facade re-exporting `Engine`, `Context`, `Value`, `VtlObject`, `render`, and `render_strict`.
- `examples/`: Runnable `.vm` examples (`examples/basic` with custom `VtlObject` and block macros; `examples/report` with `#include`/`#parse`/`#define`/`#evaluate` in strict mode; `examples/codegen` generating SQL DDL & MoonBit structs using `SpaceGobbling::Structured`).
- `cmd/vtl_cli/`: Runnable CLI tool (`--template`, `--var k=v`, `--strict`, `--gobble lines|structured|bc|none`).
- `cmd/web_demo/` & `web/`: Interactive browser VTL Playground compiled from MoonBit to JS (`moon build --target js --release cmd/web_demo`) and deployed via GitHub Pages.
- `testdata/upstream/`: 28 unmodified `.vm` / `compare/*.cmp` regression fixtures from `apache/velocity-engine` verified byte-for-byte in `eval/upstream_conformance_test.mbt`.

## Upstream Conformance Alignment

`eval/upstream_conformance_test.mbt` performs exact byte-for-byte comparison against **28 unmodified upstream `.vm` / `.cmp` fixtures** from `apache/velocity-engine` (`range`, `comment`, `comment-eof`, `escape`, `escape2`, `interpolation`, `logical`, `equality`, `if`, `ifstatement`, `curly-directive`, `foreach-variable`, `foreach-array`, `foreach-map`, `foreach-null-list`, `loop`, `arithmetic`, `map`, `block`, `quotes`, `array`, `formal`, `shorthand`, `newline`, `stop1`, `stop2`, `stop3`, `velocimacro2`):
- Fixtures requiring Java helper objects (`$provider.concat` in `interpolation.vm`, `$templatenumber1` in `logical.vm`) are faithfully reproduced using MoonBit's `VtlObject` trait (`TestProvider`, `TemplateNum`).
- Upstream fixtures that specifically exercise Java reflection / JVM classes (e.g., `classloader`, `method_reflection`, Java `Calendar`/`Math` static reflection) are out of scope per the non-reflection boundary above.

## Installation

Published on [mooncakes.io](https://mooncakes.io/docs/chgttyyr/velocity):

```bash
moon add chgttyyr/velocity@0.1.2
```

## Quick Start & Reproducible Verification

Requires MoonBit toolchain `>= 1.0.0-rc3` (verified on `moonc v1.0.0-rc3` in CI, zero external dependencies).

### Library Usage

```moonbit
let ctx = @velocity.Context::new()
ctx.set("name", @velocity.Str("MoonBit"))
ctx.set("items", @velocity.List([@velocity.Str("VTL"), @velocity.Str("Macros"), @velocity.Str("Strict")]))

let tpl =
  #|Hello ${name|'Guest'}!
  #|#foreach($item in $items)$foreach.count. $item
  #|#end
let output = @velocity.render(tpl, ctx)
```

### Verification Commands

```bash
# 1. Format & strict static check
moon fmt --check
moon check --deny-warn

# 2. Run all unit, negative, and upstream byte-for-byte conformance tests (all 4 targets)
moon test --target native
moon test --target wasm-gc
moon test --target wasm
moon test --target js

# 3. Run the VTL examples, CLI, and benchmarks
moon run --target native examples/basic
moon run --target native examples/report
moon run --target native examples/codegen
moon run --target native cmd/vtl_cli -- --template 'Hello $name! #foreach($i in [1..3])$i #end' --var name=MoonBit
moon bench --target native eval
```

## License & Attribution

Licensed under the [Apache License, Version 2.0](LICENSE). See [NOTICE](NOTICE) and [testdata/upstream/NOTICE](testdata/upstream/NOTICE) for required third-party copyright and attribution notices.

This product includes test materials (`testdata/upstream/` and the embedded `.vm` / `.cmp` fixtures in `eval/upstream_conformance_test.mbt`) copied from **Apache Velocity** ([apache/velocity-engine](https://github.com/apache/velocity-engine)), Copyright (C) 2000-2007 The Apache Software Foundation, developed at The Apache Software Foundation (http://www.apache.org/) and distributed under the Apache License, Version 2.0.

Engine design and behavior were also informed by the official [Apache Velocity 2.4 VTL Reference](https://velocity.apache.org/engine/2.4/vtl-reference.html).
