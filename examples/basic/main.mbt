///|
/// Custom MoonBit object exposed to VTL templates via `@velocity.VtlObject`.
struct OrderItem {
  name : String
  qty : Int64
  unit_price : Int64
}

///|
impl @velocity.VtlObject for OrderItem with fn get_property(self, prop) {
  match prop {
    "name" => Some(@velocity.Value::Str(self.name))
    "qty" => Some(@velocity.Value::Int(self.qty))
    "unitPrice" => Some(@velocity.Value::Int(self.unit_price))
    "subtotal" => Some(@velocity.Value::Int(self.qty * self.unit_price))
    _ => None
  }
}

///|
impl @velocity.VtlObject for OrderItem with fn call_method(self, name, args) {
  match name {
    "formatLine" => {
      let currency = if args.length() >= 1 {
        args[0].to_vtl_string()
      } else {
        "$"
      }
      let total = self.qty * self.unit_price
      Some(
        @velocity.Value::Str("\{self.name} x\{self.qty} = \{currency}\{total}"),
      )
    }
    _ => None
  }
}

///|
impl @velocity.VtlObject for OrderItem with fn to_vtl_string(self) {
  "\{self.name}(x\{self.qty})"
}

///|
fn main {
  let ctx = @velocity.Context::new()
  ctx.set("customer", @velocity.Value::Str("Alice"))
  ctx.set(
    "items",
    @velocity.Value::List([
      @velocity.Value::Object({
        name: "MoonBit Handbook",
        qty: 2L,
        unit_price: 45L,
      }),
      @velocity.Value::Object({
        name: "Mechanical Keycap",
        qty: 1L,
        unit_price: 120L,
      }),
    ]),
  )

  let vm_template =
    #|## Basic VTL Invoice Example
    #|#macro(section $title)
    #|=== $title ===
    #|$!bodyContent
    #|#end
    #|#@section("Order Summary for $customer")
    #|#set($total = 0)
    #|#foreach($item in $items)
    #|$foreach.count. $item.formatLine("USD ")
    #|#set($total = $total + $item.subtotal)
    #|#end
    #|Total: USD $total
    #|Note: $!optionalNote (undefined literal: $unassignedVar)
    #|#end
  let rendered = @velocity.render(vm_template, ctx) catch {
    err => "Render error: \{err}"
  }
  println(rendered)
}
