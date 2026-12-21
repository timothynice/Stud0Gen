#!/usr/bin/env python3
"""Local MCP stdio adapter for Stud0Gen. No network listener or inference dependency."""
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys
import uuid

ROOT = Path(__file__).resolve().parent.parent
FIELDS = {
    "videoInputs": {"type": "object", "description": "LTX 2.5 only: endImage (absolute path), keyframes (imagePath, frameIndex, strength), audio (boolean). Up to ten timed keyframes instead of start/end images.", "properties": {"cameraMotion": {"type": "string", "enum": ["none", "dolly_in", "dolly_out", "dolly_left", "dolly_right", "jib_up", "jib_down", "static", "focus_shift"]}, "endImage": {"type": "string"}, "audio": {"type": "boolean"}, "keyframes": {"type": "array", "maxItems": 10, "items": {"type": "object", "properties": {"imagePath": {"type": "string"}, "frameIndex": {"type": "integer"}, "strength": {"type": "number"}}, "required": ["imagePath", "frameIndex", "strength"], "additionalProperties": False}}}, "additionalProperties": False},
    "id": {"type": "string", "description": "Optional UUID for this job."},
    "modelID": {"type": "string", "description": "ID returned by models."},
    "prompt": {"type": "string"},
    "negativePrompt": {"type": "string"},
    "width": {"type": "integer"}, "height": {"type": "integer"},
    "frames": {"type": "integer"}, "steps": {"type": "integer"},
    "guidance": {"type": "number"},
    "seed": {"type": "integer", "minimum": 0, "maximum": 4294967295},
    "inputImage": {"type": "string", "description": "Absolute path to one local image: a start image for video, a reference image for stills. No end-frame or multiple-image inputs."},
    "mode": {"type": "string", "description": "H3 only: Fast · 4 steps or Base · 49 steps."},
}

def schema(properties=None, required=None):
    return {"type": "object", "properties": properties or {}, "required": required or [], "additionalProperties": False}

TOOLS = [
    {"name": "models", "description": "List local generation model IDs, defaults and required files.", "inputSchema": schema()},
    {"name": "doctor", "description": "Check native app and local control-library availability.", "inputSchema": schema()},
    {"name": "generate", "description": "Queue a local image or video generation in the native app. Returns a job ID; use status or wait. Never sends the prompt to a hosted inference service.", "inputSchema": schema(FIELDS, ["modelID", "prompt"])},
    {"name": "asset_kit", "description": "Queue three named image assets for a website, app launch or game. Returns job IDs and requests for a portable agent manifest. Uses the native queue; does not create a kit-panel record. On partial failure, keep returned IDs and never resubmit the whole kit.", "inputSchema": schema({"template": {"type": "string", "enum": ["website", "app-launch", "game"]}, "brief": {"type": "string"}, "modelID": {"type": "string"}, "seed": FIELDS["seed"]}, ["template", "brief", "modelID"])},
    {"name": "status", "description": "Read a job's current state and output paths.", "inputSchema": schema({"id": {"type": "string"}}, ["id"])},
    {"name": "wait", "description": "Wait up to 60 seconds for a job. A timeout leaves the job running; call again to continue waiting.", "inputSchema": schema({"id": {"type": "string"}, "timeout": {"type": "integer", "minimum": 1, "maximum": 60, "default": 30}}, ["id"])},
    {"name": "cancel", "description": "Request cancellation of a particular queued or active job.", "inputSchema": schema({"id": {"type": "string"}}, ["id"])},
]
for tool in TOOLS:
    tool["annotations"] = {"readOnlyHint": tool["name"] in ("models", "doctor", "status", "wait"), "destructiveHint": tool["name"] == "cancel", "idempotentHint": tool["name"] not in ("generate", "asset_kit"), "openWorldHint": False}

def executable():
    candidates = [os.environ.get("STUD0GEN_CLI"), "/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl", str(ROOT / ".build/release/Stud0GenControl"), str(ROOT / ".build/debug/Stud0GenControl"), str(Path.home() / ".local/bin/stud0gen"), shutil.which("stud0gen")]
    for candidate in candidates:
        if candidate and os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    raise RuntimeError("Stud0Gen CLI is missing. Install Stud0Gen or build: swift build -c release --product Stud0GenControl")

def call(name, args):
    if not isinstance(name, str):
        raise ValueError("Tool name must be a string")
    definition = next((tool for tool in TOOLS if tool["name"] == name), None)
    if definition is None:
        raise ValueError("Unknown tool: " + name)
    properties = definition["inputSchema"]["properties"]
    unknown = set(args) - set(properties)
    if unknown:
        raise ValueError("Unknown field(s): " + ", ".join(sorted(unknown)))
    for field in definition["inputSchema"]["required"]:
        if field not in args:
            raise ValueError(field + " is required")
    for field, value in args.items():
        rule = properties[field]
        kind = rule["type"]
        valid = (isinstance(value, dict) if kind == "object" else
                 isinstance(value, str) if kind == "string" else
                 isinstance(value, int) and not isinstance(value, bool) if kind == "integer" else
                 isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value))
        if not valid:
            raise ValueError(field + " must be " + ("an " if kind == "integer" else "a ") + kind)
        if "enum" in rule and value not in rule["enum"]:
            raise ValueError(field + " must be one of: " + ", ".join(rule["enum"]))
        if "minimum" in rule and value < rule["minimum"]:
            raise ValueError(field + " is below its minimum")
        if "maximum" in rule and value > rule["maximum"]:
            raise ValueError(field + " exceeds its maximum")
    if name == "asset_kit":
        return asset_kit(args)
    stdin = None
    timeout = 20
    command = [executable()]
    library = os.environ.get("STUD0GEN_LIBRARY")
    if library:
        command += ["--library", library]
    if name == "generate":
        unknown = set(args) - set(FIELDS)
        if unknown:
            raise ValueError("Unknown generation field(s): " + ", ".join(sorted(unknown)))
        if not args.get("modelID") or not args.get("prompt"):
            raise ValueError("modelID and prompt are required")
        command += ["generate", "--request", "-"]
        stdin = json.dumps(args)
    elif name in ("status", "wait", "cancel"):
        if not isinstance(args.get("id"), str):
            raise ValueError("id is required")
        command += [name, args["id"]]
        if name == "wait":
            seconds = args.get("timeout", 30)
            if not isinstance(seconds, int) or not 1 <= seconds <= 60:
                raise ValueError("timeout must be an integer between 1 and 60 seconds")
            command += ["--timeout", str(seconds)]
            timeout = seconds + 10
    else:
        command += [name]
    result = subprocess.run(command, input=stdin, text=True, capture_output=True, timeout=timeout)
    try:
        data = json.loads(result.stdout) if result.stdout.strip() else None
    except json.JSONDecodeError:
        raise RuntimeError("The local CLI returned an invalid JSON response")
    if result.returncode not in (0, 2):
        if data is not None:
            return {"content": [{"type": "text", "text": json.dumps(data, indent=2)}], "isError": True}
        try:
            detail = json.loads(result.stderr).get("error", "Local command failed")
        except (ValueError, AttributeError):
            detail = result.stderr.strip() or "Local command failed"
        raise RuntimeError(detail)
    if result.returncode == 2:
        data = {"timedOut": True, "status": data, "detail": "The job continues running. Use status or wait again."}
    return {"content": [{"type": "text", "text": json.dumps(data, indent=2)}], "isError": False}

KIT_SPECS = {
    "website": [("hero-desktop", 1024, 576, "Wide website hero artwork, main subject on the right with quiet negative space on the left for a headline."), ("hero-mobile", 576, 1024, "Portrait website hero artwork, central subject with quiet space above for a headline."), ("supporting-art", 768, 768, "Square supporting editorial illustration, clear focal point and restrained detail.")],
    "app-launch": [("launch-hero", 1024, 576, "Cinematic app launch hero artwork with room for a headline."), ("screenshot-background", 576, 1024, "Subtle portrait abstract background for an app screenshot, generous quiet central area."), ("social-art", 1024, 1024, "Square promotional artwork with a striking central composition.")],
    "game": [("title-background", 1024, 576, "Wide game title screen background with quiet central space for interface elements."), ("level-background", 1024, 576, "Wide game environment background with a clear readable play area."), ("menu-background", 1024, 576, "Wide atmospheric game menu background, low contrast central region for readable controls.")],
}

def asset_kit(args):
    brief = args["brief"].strip()
    if not brief:
        raise ValueError("brief must contain a description")
    models_response = call("models", {})
    if models_response["isError"]:
        return models_response
    models = json.loads(models_response["content"][0]["text"])
    model = next((item for item in models if isinstance(item, dict) and item.get("id") == args["modelID"]), None) if isinstance(models, list) else None
    if model is None or model.get("mediaKind") != "image":
        raise ValueError("asset_kit requires an image modelID returned by models")
    planned = []
    for index, (name, width, height, instruction) in enumerate(KIT_SPECS[args["template"]]):
        request = {"id": str(uuid.uuid4()), "modelID": model["id"], "prompt": brief + "\n\n" + instruction + " No text, lettering, logos or watermarks.", "width": width, "height": height, "frames": 1, "seed": (args.get("seed", 42) + index) % 4294967296}
        if len(request["prompt"].encode("utf-8")) > 8000:
            raise ValueError("brief is too long for the generation prompt limit")
        planned.append({"name": name, "filename": name + ".png", "id": request["id"], "request": request, "submitted": False})
    failed = False
    for asset in planned:
        try:
            result = call("generate", asset["request"])
            asset["receipt"] = json.loads(result["content"][0]["text"])
            if result["isError"]:
                failed = True
                break
            asset["submitted"] = True
        except (ValueError, RuntimeError, OSError, subprocess.TimeoutExpired) as error:
            asset["error"] = str(error)
            asset["submissionUncertain"] = True
            failed = True
            break
    manifest = {"template": args["template"], "brief": brief, "assets": planned, "detail": "Keep these IDs. Use status/wait per asset. If submission is uncertain, check its ID before retrying. Generation is local; this manifest is not a native kit-panel record."}
    return {"content": [{"type": "text", "text": json.dumps(manifest, indent=2)}], "isError": failed}

def dispatch(request):
    method = request.get("method")
    params = request.get("params") or {}
    if not isinstance(params, dict):
        raise ValueError("params must be an object")
    if method == "initialize":
        return {"protocolVersion": params.get("protocolVersion", "2024-11-05"), "capabilities": {"tools": {"listChanged": False}}, "serverInfo": {"name": "stud0gen", "version": "2.2.0"}, "instructions": "Generate locally through the native Stud0Gen app. List models and run doctor first. Wait in bounded intervals. Output paths are local files."}
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": TOOLS}
    if method == "tools/call":
        try:
            arguments = params.get("arguments") or {}
            if not isinstance(arguments, dict):
                raise ValueError("arguments must be an object")
            return call(params.get("name"), arguments)
        except (ValueError, RuntimeError, OSError, subprocess.TimeoutExpired) as error:
            return {"content": [{"type": "text", "text": str(error)}], "isError": True}
    raise LookupError("Method not found")

def main():
    for line in sys.stdin:
        try:
            request = json.loads(line)
            if not isinstance(request, dict):
                raise ValueError("Request must be an object")
            if "id" not in request:  # notifications, including initialized/cancelled
                continue
            try:
                response = {"jsonrpc": "2.0", "id": request["id"], "result": dispatch(request)}
            except LookupError:
                response = {"jsonrpc": "2.0", "id": request["id"], "error": {"code": -32601, "message": "Method not found"}}
        except (ValueError, TypeError):
            response = {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "Invalid JSON-RPC request"}}
        print(json.dumps(response), flush=True)

if __name__ == "__main__":
    main()
