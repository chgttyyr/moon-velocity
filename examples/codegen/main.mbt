///|
/// Runnable VTL Codegen example demonstrating `SpaceGobbling::Structured`
/// and `strict_mode = true` to generate clean SQL DDL and MoonBit structs
/// from a structured schema model.
struct FieldSpec {
  name : String
  sql_type : String
  mbt_type : String
  nullable : Bool
}

///|
impl @velocity.VtlObject for FieldSpec with fn get_property(self, prop) {
  match prop {
    "name" => Some(@velocity.Value::Str(self.name))
    "sqlType" => Some(@velocity.Value::Str(self.sql_type))
    "mbtType" => Some(@velocity.Value::Str(self.mbt_type))
    "nullable" => Some(@velocity.Value::Bool(self.nullable))
    _ => None
  }
}

///|
impl @velocity.VtlObject for FieldSpec with fn call_method(_self, _name, _args) {
  None
}

///|
impl @velocity.VtlObject for FieldSpec with fn to_vtl_string(self) {
  "\{self.name}:\{self.mbt_type}"
}

///|
fn main {
  let ctx = @velocity.Context::new()
  ctx.set("table", @velocity.Value::Str("users"))
  ctx.set("structName", @velocity.Value::Str("UserRecord"))
  ctx.set(
    "fields",
    @velocity.Value::List([
      @velocity.Value::Object({
        name: "id",
        sql_type: "BIGINT PRIMARY KEY",
        mbt_type: "Int64",
        nullable: false,
      }),
      @velocity.Value::Object({
        name: "username",
        sql_type: "TEXT",
        mbt_type: "String",
        nullable: false,
      }),
      @velocity.Value::Object({
        name: "bio",
        sql_type: "TEXT",
        mbt_type: "String?",
        nullable: true,
      }),
    ]),
  )

  let vm =
    #|## Generated SQL + MoonBit model
    #|CREATE TABLE $table (
    #|  #foreach($f in $fields)
    #|    #if($f.nullable)
    #|      #set($nullMod = "")
    #|    #else
    #|      #set($nullMod = " NOT NULL")
    #|    #end
    #|    #if($foreach.hasNext)
    #|      #set($comma = ",")
    #|    #else
    #|      #set($comma = "")
    #|    #end
    #|    $f.name $f.sqlType$nullMod$comma
    #|  #end
    #|);
    #|
    #|pub struct $structName {
    #|  #foreach($f in $fields)
    #|    $f.name : $f.mbtType
    #|  #end
    #|}
  let eng = @velocity.Engine::new(config={
    ..@velocity.EngineConfig::strict(),
    space_gobbling: @velocity.SpaceGobbling::Structured,
  })
  let out = eng.render(vm, ctx) catch { err => "Codegen error: \{err}" }
  println(out)
}
