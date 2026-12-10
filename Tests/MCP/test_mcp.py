import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]

class MCPProtocolTests(unittest.TestCase):
    def test_handshake_queue_wait_and_errors_over_real_stdio(self):
        with tempfile.TemporaryDirectory() as folder:
            cli = Path(folder) / "stud0gen"
            cli.write_text('''#!/usr/bin/env python3
import json,sys
args=sys.argv[1:]
if args[0]=='generate':
 request=json.load(sys.stdin)
 print(json.dumps({'id':'job-id','state':'Queued','prompt':request['prompt']}))
elif args[0]=='wait':
 if args[1]=='failed-job':
  print(json.dumps({'id':args[1],'state':'Failed','detail':'Runtime exited'}));sys.exit(1)
 print(json.dumps({'id':args[1],'state':'Generating'}));sys.exit(2)
elif args[0]=='doctor':
 print(json.dumps({'error':'Engine missing'}),file=sys.stderr);sys.exit(1)
else: print(json.dumps({'models':['flux2-klein']}))
''')
            cli.chmod(0o700)
            requests = [
                {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-03-26"}},
                {"jsonrpc": "2.0", "method": "notifications/initialized"},
                {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
                {"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {"name": "generate", "arguments": {"modelID": "flux2-klein", "prompt": "Glass; $(never execute)\n'quoted'"}}},
                {"jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": {"name": "wait", "arguments": {"id": "job-id", "timeout": 1}}},
                {"jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": {"name": "doctor"}},
                {"jsonrpc": "2.0", "id": 6, "method": "unknown"},
                {"jsonrpc": "2.0", "id": 7, "method": "tools/call", "params": {"name": "wait", "arguments": {"id": "failed-job", "timeout": 1}}},
            ]
            result = subprocess.run([sys.executable, str(ROOT / "scripts/stud0gen-mcp.py")], input="\n".join(json.dumps(x) for x in requests)+"\n", text=True, capture_output=True, env={**os.environ, "STUD0GEN_CLI": str(cli), "STUD0GEN_LIBRARY": ""}, check=True)
            responses = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(len(responses), 7)  # no response to notifications
            self.assertEqual(responses[0]["result"]["protocolVersion"], "2025-03-26")
            self.assertEqual({tool["name"] for tool in responses[1]["result"]["tools"]}, {"models", "doctor", "generate", "asset_kit", "status", "wait", "cancel"})
            queued = json.loads(responses[2]["result"]["content"][0]["text"])
            self.assertEqual(queued["prompt"], requests[3]["params"]["arguments"]["prompt"])
            timed = json.loads(responses[3]["result"]["content"][0]["text"])
            self.assertTrue(timed["timedOut"])
            self.assertEqual(timed["status"]["state"], "Generating")
            self.assertTrue(responses[4]["result"]["isError"])
            self.assertIn("Engine missing", responses[4]["result"]["content"][0]["text"])
            self.assertEqual(responses[5]["error"]["code"], -32601)
            self.assertTrue(responses[6]["result"]["isError"])
            failed = json.loads(responses[6]["result"]["content"][0]["text"])
            self.assertEqual(failed["state"], "Failed")
            self.assertEqual(result.stderr, "")

    def test_asset_kits_preserve_named_ids_and_stop_after_partial_failure(self):
        with tempfile.TemporaryDirectory() as folder:
            cli = Path(folder) / "stud0gen"
            log = Path(folder) / "requests.jsonl"
            cli.write_text('''#!/usr/bin/env python3
import json,sys,os
args=sys.argv[1:]
if args[0]=='models':
 print(json.dumps([{'id':'sdxl','mediaKind':'image'},{'id':'video','mediaKind':'video'}]))
else:
 request=json.load(sys.stdin)
 with open(os.environ['KIT_LOG'],'a') as f: f.write(json.dumps(request)+'\\n')
 if 'FAIL' in request['prompt'] and request['width']==576:
  print(json.dumps({'error':'Rejected second asset'}));sys.exit(1)
 print(json.dumps({'id':request['id'],'state':'Queued'}))
''')
            cli.chmod(0o700)
            arguments = [
                {"template": "website", "brief": "Glass; $(literal)", "modelID": "sdxl", "seed": 4294967295},
                {"template": "website", "brief": "FAIL", "modelID": "sdxl"},
                {"template": "game", "brief": "A forest", "modelID": "video"},
            ]
            messages = [{"jsonrpc": "2.0", "id": i, "method": "tools/call", "params": {"name": "asset_kit", "arguments": args}} for i, args in enumerate(arguments)]
            result = subprocess.run([sys.executable, str(ROOT / "scripts/stud0gen-mcp.py")], input="\n".join(json.dumps(x) for x in messages)+"\n", text=True, capture_output=True, env={**os.environ, "STUD0GEN_CLI": str(cli), "STUD0GEN_LIBRARY": "", "KIT_LOG": str(log)}, check=True)
            responses = [json.loads(line)["result"] for line in result.stdout.splitlines()]
            self.assertFalse(responses[0]["isError"])
            assets = json.loads(responses[0]["content"][0]["text"])["assets"]
            self.assertEqual([a["name"] for a in assets], ["hero-desktop", "hero-mobile", "supporting-art"])
            self.assertEqual([a["request"]["seed"] for a in assets], [4294967295, 0, 1])
            self.assertEqual(len({a["id"] for a in assets}), 3)
            for asset in assets:
                self.assertTrue(asset["submitted"])
                self.assertEqual(asset["receipt"]["id"], asset["id"])
                self.assertIn("$(literal)", asset["request"]["prompt"])
            self.assertTrue(responses[1]["isError"])
            partial = json.loads(responses[1]["content"][0]["text"])["assets"]
            self.assertEqual([a["submitted"] for a in partial], [True, False, False])
            self.assertIn("Rejected second asset", str(partial[1]["receipt"]))
            self.assertTrue(responses[2]["isError"])
            self.assertIn("image modelID", responses[2]["content"][0]["text"])
            self.assertEqual(len(log.read_text().splitlines()), 5)
            self.assertEqual(result.stderr, "")

    def test_strict_arguments_and_invalid_tool_name_do_not_crash_server(self):
        bad_calls = [
            ("asset_kit", {"template": "invalid", "brief": "Brief", "modelID": "sdxl"}, "template must be one of"),
            ("asset_kit", {"template": "website", "brief": "Brief", "modelID": "sdxl", "seed": True}, "seed must be an integer"),
            ("models", {"unexpected": True}, "Unknown field"),
            ("wait", {"id": "job", "timeout": "60"}, "timeout must be an integer"),
            ("generate", {"modelID": "flux2-klein", "prompt": "A sphere", "seed": True}, "seed must be an integer"),
            ({"bad": "name"}, {}, "Tool name must be a string"),
        ]
        messages = [{"jsonrpc": "2.0", "id": i, "method": "tools/call", "params": {"name": name, "arguments": args}} for i, (name, args, _) in enumerate(bad_calls)]
        result = subprocess.run([sys.executable, str(ROOT / "scripts/stud0gen-mcp.py")], input="\n".join(json.dumps(x) for x in messages)+"\n", text=True, capture_output=True, check=True)
        responses = [json.loads(line) for line in result.stdout.splitlines()]
        self.assertEqual(len(responses), len(bad_calls))
        for response, (_, _, error) in zip(responses, bad_calls):
            self.assertTrue(response["result"]["isError"])
            self.assertIn(error, response["result"]["content"][0]["text"])
        self.assertEqual(result.stderr, "")

if __name__ == "__main__": unittest.main()
