"""Fixed synthetic examples for the disposable loopback server only."""
import schemathesis

origin = "http://127.0.0.1:3280"
headers = {"x-installation": "1" * 64}
for action, code, fields in [
    ("init", 200, {"wards": "array", "categories": "array"}),
    ("boardAdmin", 401, {"error": "string"}),
]:
    response = {"type": "object", "required": list(fields), "properties": {
        key: {"type": kind, **({"items": {}} if kind == "array" else {})}
        for key, kind in fields.items()
    }}
    if code == 401:
        response["additionalProperties"] = False
    operation = {
        "requestBody": {"content": {"application/json": {"schema": {
            "type": "object", "required": ["action"],
            "properties": {"action": {"type": "string", "enum": [action]}}
        }}}},
        "responses": {str(code): {"description": action, "content": {
            "application/json": {"schema": response}
        }}}
    }
    schema = schemathesis.openapi.from_dict({
        "openapi": "3.0.3", "info": {"title": "Fixture", "version": "1"},
        "paths": {"/v1": {"post": operation}}
    })
    case = schema["/v1"]["POST"].Case(body={"action": action},
        media_type="application/json", headers=headers)
    result = case.call(base_url=origin, timeout=5, allow_redirects=False)
    assert result.status_code == code
    assert "no-store" in ",".join(result.headers["cache-control"])
    assert result.headers["x-content-type-options"] == ["nosniff"]
    case.validate_response(result)
    print(action, code)
