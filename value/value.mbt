///|
/// Open trait allowing MoonBit host types to expose properties, methods,
/// custom string formatting, and optional iteration to VTL templates
/// (replacing Java reflection Uberspect with explicit, type-safe MoonBit dispatch).
pub(open) trait VtlObject {
  fn get_property(Self, String) -> Value?
  fn call_method(Self, String, Array[Value]) -> Value? raise VtlError
  fn to_vtl_string(Self) -> String
  fn as_iterable(Self) -> Array[Value]? = _
  fn as_number(Self) -> Value? = _
}

///|
impl VtlObject with fn as_iterable(_self) {
  None
}

///|
impl VtlObject with fn as_number(_self) {
  None
}

///|
/// Runtime value representation in the Velocity Template Language (VTL).
///
/// `Range(start, end)` is represented lazily so wide ranges such as
/// `[0..67000000]` (from upstream `range.vm`) consume O(1) memory.
pub(all) enum Value {
  Null
  Bool(Bool)
  Int(Int64)
  Float(Double)
  Str(String)
  Range(Int64, Int64)
  List(Array[Value])
  Map(Map[String, Value])
  Object(&VtlObject)
}

///|
/// Number of elements in a lazy `Range(start, end)` (inclusive).
pub fn range_len(start : Int64, end : Int64) -> Int64 {
  if start <= end {
    end - start + 1L
  } else {
    start - end + 1L
  }
}

///|
/// Fetch the `idx`-th element (0-based) of a lazy `Range(start, end)`.
pub fn range_get(start : Int64, end : Int64, idx : Int64) -> Int64? {
  let len = range_len(start, end)
  if idx < 0L || idx >= len {
    return None
  }
  if start <= end {
    Some(start + idx)
  } else {
    Some(start - idx)
  }
}

///|
/// Format a `Double` matching Java/Velocity conventions (`4500.0`, `11.0`, `4.5E55`).
fn format_vtl_double(f : Double) -> String {
  let raw = f.to_string()
  if raw.contains("e+") {
    return raw.replace_all(old="e+", new="E")
  }
  if raw.contains("e-") {
    return raw.replace_all(old="e-", new="E-")
  }
  if !raw.contains(".") && !raw.contains("E") && !raw.contains("e") {
    return raw + ".0"
  }
  raw
}

///|
/// Format a `Value` to its VTL string representation (matching Velocity conventions:
/// lists as `[a, b]`, maps as `{k=v}`, booleans as `true`/`false`).
pub fn Value::to_vtl_string(self : Value) -> String {
  match self {
    Null => ""
    Bool(b) => if b { "true" } else { "false" }
    Int(n) => n.to_string()
    Float(f) => format_vtl_double(f)
    Str(s) => s
    Range(a, b) => {
      let buf = StringBuilder()
      buf.write_char('[')
      let len = range_len(a, b)
      let cap : Int64 = if len > 64L { 64L } else { len }
      let mut i = 0L
      while i < cap {
        if i > 0L {
          buf.write_string(", ")
        }
        match range_get(a, b, i) {
          Some(v) => buf.write_string(v.to_string())
          None => ()
        }
        i = i + 1L
      }
      if len > cap {
        buf.write_string(", ...")
      }
      buf.write_char(']')
      buf.to_string()
    }
    List(items) => {
      let buf = StringBuilder()
      buf.write_char('[')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(", ")
        }
        buf.write_string(items[i].to_vtl_string())
      }
      buf.write_char(']')
      buf.to_string()
    }
    Map(m) => {
      let buf = StringBuilder()
      buf.write_char('{')
      let mut first = true
      for entry in m {
        if !first {
          buf.write_string(", ")
        }
        first = false
        buf.write_string(entry.0)
        buf.write_char('=')
        buf.write_string(entry.1.to_vtl_string())
      }
      buf.write_char('}')
      buf.to_string()
    }
    Object(obj) => obj.to_vtl_string()
  }
}

///|
/// Velocity truthiness evaluation:
/// - `Null` and `Bool(false)` are falsy.
/// - `Bool(true)` is truthy.
/// - In Velocity 2.x, empty strings/lists/maps are falsy when checking emptiness;
///   non-zero numbers, non-empty strings/lists/maps, ranges, and objects are truthy.
pub fn Value::is_truthy(self : Value) -> Bool {
  match self {
    Null => false
    Bool(b) => b
    Int(n) => n != 0L
    Float(f) => f != 0.0
    Str(s) => s.length() > 0
    Range(_, _) => true
    List(xs) => !xs.is_empty()
    Map(m) => m.length() > 0
    Object(_) => true
  }
}

///|
/// Attempt to coerce a `Value` to an `Int64` (used by range bounds `[a..b]` and indices).
pub fn Value::to_int64_opt(self : Value) -> Int64? {
  match self {
    Int(n) => Some(n)
    Float(f) => Some(f.to_int64())
    Str(s) => parse_int64_str(s.trim().to_owned())
    _ => None
  }
}

///|
/// Parse a signed base-10 integer string into `Int64?`.
fn parse_int64_str(s : String) -> Int64? {
  let len = s.length()
  if len == 0 {
    return None
  }
  let mut idx = 0
  let mut neg = false
  let first = s[0]
  if first == '-' {
    neg = true
    idx = 1
  } else if first == '+' {
    idx = 1
  }
  if idx >= len {
    return None
  }
  let mut acc : Int64 = 0L
  while idx < len {
    let ch = s[idx]
    if ch < '0' || ch > '9' {
      return None
    }
    acc = acc * 10L + (ch.to_int() - '0'.to_int()).to_int64()
    idx = idx + 1
  }
  Some(if neg { -acc } else { acc })
}

///|
/// Attempt to coerce a `Value` to a `Double`.
pub fn Value::to_double_opt(self : Value) -> Double? {
  match self {
    Int(n) => Some(n.to_double())
    Float(f) => Some(f)
    _ => None
  }
}

///|
/// Structural equality following Velocity semantics:
/// numeric types compare by numeric value; same-type values compare directly;
/// different non-numeric types compare by their VTL string representation if one is Str,
/// or false otherwise.
pub fn Value::vtl_eq(self : Value, other : Value) -> Bool {
  match (self, other) {
    (Null, Null) => true
    (Bool(a), Bool(b)) => a == b
    (Int(a), Int(b)) => a == b
    (Float(a), Float(b)) => a == b
    (Int(a), Float(b)) => a.to_double() == b
    (Float(a), Int(b)) => a == b.to_double()
    (Str(a), Str(b)) => a == b
    (Range(a1, b1), Range(a2, b2)) => a1 == a2 && b1 == b2
    (List(xs), List(ys)) => {
      if xs.length() != ys.length() {
        return false
      }
      for i = 0; i < xs.length(); i = i + 1 {
        if !xs[i].vtl_eq(ys[i]) {
          return false
        }
      }
      true
    }
    (Map(m1), Map(m2)) => {
      if m1.length() != m2.length() {
        return false
      }
      for entry in m1 {
        match m2.get(entry.0) {
          Some(v2) => if !entry.1.vtl_eq(v2) { return false }
          None => return false
        }
      }
      true
    }
    (Null, _) | (_, Null) => false
    _ => self.to_vtl_string() == other.to_vtl_string()
  }
}

///|
/// Ordering comparison returning `-1`, `0`, or `1` (or `None` if incomparable).
pub fn Value::vtl_cmp(self : Value, other : Value) -> Int32? {
  let lhs = match self {
    Object(o) =>
      match o.as_number() {
        Some(n) => n
        None => self
      }
    _ => self
  }
  let rhs = match other {
    Object(o) =>
      match o.as_number() {
        Some(n) => n
        None => other
      }
    _ => other
  }
  match (lhs, rhs) {
    (Int(a), Int(b)) => Some(if a < b { -1 } else if a > b { 1 } else { 0 })
    (Float(a), Float(b)) => Some(if a < b { -1 } else if a > b { 1 } else { 0 })
    (Int(a), Float(b)) => {
      let af = a.to_double()
      Some(if af < b { -1 } else if af > b { 1 } else { 0 })
    }
    (Float(a), Int(b)) => {
      let bf = b.to_double()
      Some(if a < bf { -1 } else if a > bf { 1 } else { 0 })
    }
    // Per Apache Velocity 2.4.1, relational < / <= / > / >= only compares numbers
    _ => None
  }
}

///|
/// Resolve a property access `$obj.prop` on a `Value`.
pub fn Value::get_property(self : Value, prop : String) -> Value? {
  match self {
    Map(m) =>
      match m.get(prop) {
        Some(v) => Some(v)
        None =>
          match prop {
            "empty" | "isEmpty" => Some(Bool(m.length() == 0))
            "size" => Some(Int(m.length().to_int64()))
            _ => None
          }
      }
    List(xs) =>
      match prop {
        "empty" | "isEmpty" => Some(Bool(xs.is_empty()))
        "size" | "length" => Some(Int(xs.length().to_int64()))
        _ => None
      }
    Range(a, b) =>
      match prop {
        "empty" | "isEmpty" => Some(Bool(false))
        "size" | "length" => Some(Int(range_len(a, b)))
        _ => None
      }
    Str(s) =>
      match prop {
        "empty" | "isEmpty" => Some(Bool(s.length() == 0))
        "length" => Some(Int(s.length().to_int64()))
        _ => None
      }
    Object(obj) => obj.get_property(prop)
    _ => None
  }
}

///|
/// Resolve an index access `$obj[idx]` on a `Value`.
pub fn Value::get_index(self : Value, idx : Value) -> Value? {
  match self {
    List(xs) =>
      match idx.to_int64_opt() {
        Some(i64) => {
          let n = xs.length().to_int64()
          let resolved = if i64 < 0L { n + i64 } else { i64 }
          if resolved >= 0L && resolved < n {
            Some(xs[resolved.to_int()])
          } else {
            None
          }
        }
        None => None
      }
    Range(a, b) =>
      match idx.to_int64_opt() {
        Some(i64) => {
          let n = range_len(a, b)
          let resolved = if i64 < 0L { n + i64 } else { i64 }
          match range_get(a, b, resolved) {
            Some(v) => Some(Int(v))
            None => None
          }
        }
        None => None
      }
    Map(m) => m.get(idx.to_vtl_string())
    Str(s) =>
      match idx.to_int64_opt() {
        Some(i64) => {
          let i = i64.to_int()
          if i >= 0 && i < s.length() {
            Some(Str(s[i:i + 1].to_owned()))
          } else {
            None
          }
        }
        None => None
      }
    Object(obj) => obj.call_method("get", [idx]) catch { _ => None }
    _ => None
  }
}

///|
/// Call a built-in or custom method `$obj.method(args...)` on a `Value`.
pub fn Value::call_method(
  self : Value,
  name : String,
  args : Array[Value],
) -> Value? raise VtlError {
  match self {
    Str(s) => call_string_method(s, name, args)
    List(xs) => call_list_method(xs, name, args)
    Range(a, b) => call_range_method(a, b, name, args)
    Map(m) => call_map_method(m, name, args)
    Object(obj) => obj.call_method(name, args)
    Int(n) =>
      match name {
        "toString" => Some(Str(n.to_string()))
        _ => None
      }
    Float(f) =>
      match name {
        "toString" => Some(Str(f.to_string()))
        _ => None
      }
    Bool(b) =>
      match name {
        "toString" => Some(Str(if b { "true" } else { "false" }))
        _ => None
      }
    Null => None
  }
}

///|
fn call_string_method(s : String, name : String, args : Array[Value]) -> Value? {
  match name {
    "length" => Some(Int(s.length().to_int64()))
    "isEmpty" => Some(Bool(s.length() == 0))
    "toUpperCase" => Some(Str(s.to_upper()))
    "toLowerCase" => Some(Str(s.to_lower()))
    "trim" => Some(Str(s.trim().to_owned()))
    "toString" => Some(Str(s))
    "contains" =>
      if args.length() >= 1 {
        Some(Bool(s.contains(args[0].to_vtl_string())))
      } else {
        None
      }
    "startsWith" =>
      if args.length() >= 1 {
        Some(Bool(s.has_prefix(args[0].to_vtl_string())))
      } else {
        None
      }
    "endsWith" =>
      if args.length() >= 1 {
        Some(Bool(s.has_suffix(args[0].to_vtl_string())))
      } else {
        None
      }
    "equals" =>
      if args.length() >= 1 {
        Some(Bool(s == args[0].to_vtl_string()))
      } else {
        None
      }
    "equalsIgnoreCase" =>
      if args.length() >= 1 {
        Some(Bool(s.to_lower() == args[0].to_vtl_string().to_lower()))
      } else {
        None
      }
    "substring" =>
      if args.length() == 1 {
        match args[0].to_int64_opt() {
          Some(st) => {
            let start = st.to_int()
            if start >= 0 && start <= s.length() {
              Some(Str(s[start:].to_owned()))
            } else {
              None
            }
          }
          None => None
        }
      } else if args.length() >= 2 {
        match (args[0].to_int64_opt(), args[1].to_int64_opt()) {
          (Some(st), Some(en)) => {
            let start = st.to_int()
            let end = en.to_int()
            if start >= 0 && end >= start && end <= s.length() {
              Some(Str(s[start:end].to_owned()))
            } else {
              None
            }
          }
          _ => None
        }
      } else {
        None
      }
    "replace" =>
      if args.length() >= 2 {
        Some(
          Str(
            s.replace_all(
              old=args[0].to_vtl_string(),
              new=args[1].to_vtl_string(),
            ),
          ),
        )
      } else {
        None
      }
    "split" =>
      if args.length() >= 1 {
        let sep = args[0].to_vtl_string()
        let out : Array[Value] = []
        for part in s.split(sep) {
          out.push(Str(part.to_owned()))
        }
        Some(List(out))
      } else {
        None
      }
    "indexOf" =>
      if args.length() >= 1 {
        match s.find(args[0].to_vtl_string()) {
          Some(idx) => Some(Int(idx.to_int64()))
          None => Some(Int(-1L))
        }
      } else {
        None
      }
    "charAt" =>
      if args.length() >= 1 {
        match args[0].to_int64_opt() {
          Some(i64) => {
            let i = i64.to_int()
            if i >= 0 && i < s.length() {
              Some(Str(s[i:i + 1].to_owned()))
            } else {
              None
            }
          }
          None => None
        }
      } else {
        None
      }
    _ => None
  }
}

///|
fn call_list_method(
  xs : Array[Value],
  name : String,
  args : Array[Value],
) -> Value? {
  match name {
    "size" | "length" => Some(Int(xs.length().to_int64()))
    "isEmpty" => Some(Bool(xs.is_empty()))
    "get" =>
      if args.length() >= 1 {
        match args[0].to_int64_opt() {
          Some(i64) => {
            let i = i64.to_int()
            if i >= 0 && i < xs.length() {
              Some(xs[i])
            } else {
              None
            }
          }
          None => None
        }
      } else {
        None
      }
    "contains" =>
      if args.length() >= 1 {
        let target = args[0]
        for item in xs {
          if item.vtl_eq(target) {
            return Some(Bool(true))
          }
        }
        Some(Bool(false))
      } else {
        None
      }
    "add" =>
      if args.length() >= 1 {
        xs.push(args[0])
        Some(Bool(true))
      } else {
        None
      }
    "set" =>
      if args.length() >= 2 {
        match args[0].to_int64_opt() {
          Some(i64) => {
            let i = i64.to_int()
            if i >= 0 && i < xs.length() {
              let old = xs[i]
              xs[i] = args[1]
              Some(old)
            } else {
              None
            }
          }
          None => None
        }
      } else {
        None
      }
    "clear" => {
      xs.clear()
      Some(Null)
    }
    _ => None
  }
}

///|
fn call_range_method(
  a : Int64,
  b : Int64,
  name : String,
  args : Array[Value],
) -> Value? {
  match name {
    "size" | "length" => Some(Int(range_len(a, b)))
    "isEmpty" => Some(Bool(false))
    "get" =>
      if args.length() >= 1 {
        match args[0].to_int64_opt() {
          Some(i) =>
            match range_get(a, b, i) {
              Some(v) => Some(Int(v))
              None => None
            }
          None => None
        }
      } else {
        None
      }
    _ => None
  }
}

///|
fn call_map_method(
  m : Map[String, Value],
  name : String,
  args : Array[Value],
) -> Value? {
  match name {
    "size" => Some(Int(m.length().to_int64()))
    "isEmpty" => Some(Bool(m.length() == 0))
    "get" =>
      if args.length() >= 1 {
        m.get(args[0].to_vtl_string())
      } else {
        None
      }
    "put" =>
      if args.length() >= 2 {
        let key = args[0].to_vtl_string()
        let prev = m.get(key)
        m[key] = args[1]
        match prev {
          Some(v) => Some(v)
          None => Some(Null)
        }
      } else {
        None
      }
    "remove" =>
      if args.length() >= 1 {
        let key = args[0].to_vtl_string()
        let prev = m.get(key)
        m.remove(key)
        match prev {
          Some(v) => Some(v)
          None => Some(Null)
        }
      } else {
        None
      }
    "containsKey" =>
      if args.length() >= 1 {
        Some(Bool(m.contains(args[0].to_vtl_string())))
      } else {
        None
      }
    "keySet" => {
      let keys : Array[Value] = []
      for entry in m {
        keys.push(Str(entry.0))
      }
      Some(List(keys))
    }
    "values" => {
      let vals : Array[Value] = []
      for entry in m {
        vals.push(entry.1)
      }
      Some(List(vals))
    }
    "clear" => {
      m.clear()
      Some(Null)
    }
    _ => None
  }
}
