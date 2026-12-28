const PRESETS = [
  {
    name: "1. Velocity 2.4.1 Essentials (${ref|default}, #foreach, #macro)",
    gobbling: "lines",
    strict: false,
    vars: "user=MoonBit Developer\nitems=[Parser, Evaluator, Macros, Strict Mode]\ncount=4",
    template: `#include("header.vm")
Hello \${user|'Guest'}! (Fallback demo: \${missing|'Default Value'})

#macro(bullet $idx $label)
  $idx. $label
#end
Features ($count):
#foreach($item in $items)
#bullet($foreach.count $item)
#end

#parse("footer.vm")`
  },
  {
    name: "2. Block Macro (#@card), #define & Outer #break($foreach.parent)",
    gobbling: "lines",
    strict: false,
    vars: "title=Matrix Search\ntarget=2",
    template: `#macro(card $heading)
+--- $heading ---+
$!bodyContent+----------------+
#end
#define($summary)Stopped cleanly at row $target#end
#@card($title)
#foreach($r in [1..3])
  #foreach($c in [1..3])
    ($r,$c)#if($r == $target && $c == 2) -> HIT!#break($foreach.parent)#end
  #end
#end
#end

$summary`
  },
  {
    name: "3. Backslash Escaping & Undefined References",
    gobbling: "lines",
    strict: false,
    vars: "defined=42",
    template: `Defined ref:     $defined
Escaped once:    \\$defined
Escaped twice:   \\\\$defined
Undefined ref:   $undef
Silent undef:    "$!undef"
Formal silent:   "$!{undef}"
Literal \${!foo}: \${!undef}`
  },
  {
    name: "4. Strict Mode Error Diagnostics",
    gobbling: "lines",
    strict: true,
    vars: "name=Velocity",
    template: `Valid: $name
Safe fallback in strict mode: \${optional|'fallback'}
Unbound reference triggers StrictReferenceError: $doesNotExist`
  }
];

const presetEl = document.getElementById("preset");
const gobblingEl = document.getElementById("gobbling");
const strictEl = document.getElementById("strict");
const templateEl = document.getElementById("template");
const varsEl = document.getElementById("vars");
const outputEl = document.getElementById("output");
const statusEl = document.getElementById("status");

let renderFn = null;

function runRender() {
  if (!renderFn) return;
  const t0 = performance.now();
  const res = renderFn(
    templateEl.value,
    varsEl.value,
    strictEl.checked,
    gobblingEl.value
  );
  const ms = (performance.now() - t0).toFixed(2);
  if (res.startsWith("OK:")) {
    outputEl.classList.remove("error");
    outputEl.textContent = res.slice(3);
    statusEl.className = "badge ok";
    statusEl.textContent = `Rendered in ${ms} ms`;
  } else {
    outputEl.classList.add("error");
    outputEl.textContent = res.startsWith("ERR:") ? res.slice(4) : res;
    statusEl.className = "badge err";
    statusEl.textContent = "VTL Error";
  }
}

function loadPreset(idx) {
  const p = PRESETS[idx];
  templateEl.value = p.template;
  varsEl.value = p.vars;
  gobblingEl.value = p.gobbling;
  strictEl.checked = p.strict;
  runRender();
}

PRESETS.forEach((p, i) => {
  const opt = document.createElement("option");
  opt.value = String(i);
  opt.textContent = p.name;
  presetEl.appendChild(opt);
});

presetEl.addEventListener("change", () => loadPreset(Number(presetEl.value)));
templateEl.addEventListener("input", runRender);
varsEl.addEventListener("input", runRender);
gobblingEl.addEventListener("change", runRender);
strictEl.addEventListener("change", runRender);

async function init() {
  try {
    const mod = await import("./web_demo.js");
    renderFn = mod.render_playground;
    loadPreset(0);
  } catch (err) {
    statusEl.className = "badge err";
    statusEl.textContent = "Engine bundle not found";
    outputEl.classList.add("error");
    outputEl.textContent =
      "To run locally, build the JS bundle first:\n" +
      "  moon build --target js --release cmd/web_demo\n" +
      "  cp _build/js/release/build/cmd/web_demo/web_demo.js web/web_demo.js\n\n" +
      String(err);
  }
}

init();
