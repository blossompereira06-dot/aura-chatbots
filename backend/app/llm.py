from __future__ import annotations
import json, time
from google import genai
from google.genai import types

from .tools import Ctx, Tool

MAX_STEPS = 4


def make_client(api_key: str):
    return genai.Client(api_key=api_key)


def _declarations(tools: list[Tool]):
    return [types.Tool(function_declarations=[
        types.FunctionDeclaration(name=t.name, description=t.description, parameters_json_schema=t.schema)
        for t in tools])]


def _generate(client, model, contents, config, retries=3):
    """`model` may be a comma-separated list, e.g. "gemini-3.8-flash,gemini-3.5-flash-lite".
    Each model is tried (with short waits) when Google says 429/503; then the next one is used."""
    models = [m.strip() for m in model.split(",") if m.strip()]
    last = None
    for name in models:
        for i in range(retries):
            try:
                return client.models.generate_content(model=name, contents=contents, config=config)
            except Exception as e:
                last = e
                transient = any(c in str(e) for c in ("429", "503", "UNAVAILABLE", "RESOURCE_EXHAUSTED"))
                if not transient:
                    raise
                if i < retries - 1:
                    time.sleep(2 * (i + 1))
    raise last


def run_chat(client, model: str, system: str, tools: list[Tool], ctx: Ctx,
             history: list[dict], message: str, results: list | None = None) -> tuple[str, list[dict]]:
    """Tool-calling loop. Returns (reply_text, tools_used). If `results` is a list, every tool
    call is appended to it as {"tool","args","result"} so callers can derive follow-up actions."""
    by_name = {t.name: t for t in tools}
    contents = [types.Content(role="user" if m["role"] == "user" else "model",
                              parts=[types.Part.from_text(text=m["content"])]) for m in history]
    contents.append(types.Content(role="user", parts=[types.Part.from_text(text=message)]))
    config = types.GenerateContentConfig(
        system_instruction=system, tools=_declarations(tools), temperature=0.2, max_output_tokens=2048,
        automatic_function_calling=types.AutomaticFunctionCallingConfig(disable=True))
    used: list[dict] = []
    for _ in range(MAX_STEPS):
        resp = _generate(client, model, contents, config)
        calls = resp.function_calls or []
        if not calls:
            return (resp.text or "Sorry, I couldn't produce an answer. Please try rephrasing."), used
        contents.append(resp.candidates[0].content)
        parts = []
        for c in calls:
            tool = by_name.get(c.name)
            args = dict(c.args or {})
            result = tool.fn(args, ctx) if tool else {"error": f"unknown tool {c.name}"}
            used.append({"tool": c.name, "args": args, "ok": "error" not in result})
            if results is not None:
                results.append({"tool": c.name, "args": args, "result": result})
            parts.append(types.Part.from_function_response(name=c.name, response={"result": json.loads(json.dumps(result, default=str))}))
        contents.append(types.Content(role="user", parts=parts))
    return "That question needed too many lookups. Could you ask it more simply?", used
