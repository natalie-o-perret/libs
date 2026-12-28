import api.ApiDocs
import data.Base64
import data.Data
import data.DataPath
import data.DataQuery
import data.JsonC
import data.JsonCodec
import data.JsonHighlight
import data.JsonValidator
import data.Pretty
import data.SchemaExample
import data.TerminalColor
import data.TomlCodec
import data.XmlCodec
import data.XmlHighlight
import data.YamlCodec
import Protocols

Documents :: [].{
	operation : Str -> (Str -> Str)
	operation = |name| match name {
		"01" => |s| page(ApiDocs.scalar_page({ title: s, spec_url: "/openapi.json" }))
		"02" => |s| page(ApiDocs.swagger_page({ title: s, spec_url: "/openapi.json" }))
		"03" => |s| Data.walk(decoded(s), 0.U64, |_, _, n| Ok(n + 1)).ok_or(0).to_str()
		"04" => |s| DataPath.get(Object(Dict.from_list([("a/b", Array([String("hit")]))])), s).map_ok(text).ok_or("ERROR")
		"05" => |s| DataQuery.select(Object(Dict.from_list([("body", Array([String("hit")]))])), s).map_ok(text).ok_or("ERROR")
		"06" => |s| JsonCodec.decode(s).map_ok(text).ok_or("ERROR")
		"07" => |s| JsonValidator.check(s.to_utf8()).map_ok(|_| "valid").ok_or("ERROR")
		"08" => |s| JsonC.decode(s).map_ok(text).ok_or("ERROR")
		"09" => |s| TomlCodec.decode(s).map_ok(text).ok_or("ERROR")
		"10" => |s| XmlCodec.decode(s).map_ok(|doc| XmlCodec.encode(doc).ok_or("ERROR")).ok_or("ERROR")
		"11" => |s| YamlCodec.decode(s).map_ok(text).ok_or("ERROR")
		"12" => |s| {
			schema = decoded(s)
			SchemaExample.request(schema, schema).map_ok(text).ok_or("ERROR")
		}
		"13" => |s| Pretty.tree(decoded(s)).ok_or("ERROR")
		"14" => |s| Pretty.ndjson(decoded(s)).ok_or("ERROR")
		"15" => |s| Pretty.gron(decoded(s)).ok_or("ERROR")
		"16" => |s| JsonHighlight.render(s, False).ok_or("ERROR")
		"17" => |s| XmlHighlight.render(s, False).ok_or("ERROR")
		"18" => |s| flag(TerminalColor.enabled(Auto, { is_terminal: True, no_color: "", term: s }))
		"19" => |s| Base64.encode(s.to_utf8())
		_ => Protocols.operation(name)
	}
}

text = |value| JsonCodec.encode(value).ok_or("ERROR")

decoded = |s| JsonCodec.decode(s).ok_or(Null)

flag = |yes| if yes {
	"1"
} else {
	"0"
}

page = |html| flag(html.contains("<title>A &amp; B</title>") and html.contains("/openapi.json"))
