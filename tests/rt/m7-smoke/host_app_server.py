#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Check the official Codex app-server using a local, scripted model."""

import argparse
import json
import os
import queue
import secrets
import shlex
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


def tool_call(name, call_id, **arguments):
    return {"type": "function_call", "name": name, "call_id": call_id,
            "arguments": json.dumps(arguments)}


def reply_stream(item, number):
    response = f"fixture-{number}"
    events = [
        {"type": "response.created", "response": {"id": response}},
        {"type": "response.output_item.done", "item": item},
        {"type": "response.completed", "response": {"id": response, "usage": {
            "input_tokens": 1, "output_tokens": 1, "total_tokens": 2,
        }}},
    ]
    return "".join(f"event: {event['type']}\ndata: {json.dumps(event)}\n\n"
                   for event in events).encode()


class FixtureModel:
    def __init__(self, workspace):
        self.workspace = workspace
        self.marker = secrets.token_hex(8)
        self.calls = 0
        self.error = None
        (workspace / "source.txt").write_text(self.marker, encoding="utf-8")
        for name in ("settings.txt", "notes.txt"):
            (workspace / name).write_text("state: pending\n", encoding="utf-8")
        (workspace / "check.py").write_text(
            "from pathlib import Path\n"
            "marker = Path('source.txt').read_text(encoding='utf-8')\n"
            "for name in ('settings.txt', 'notes.txt'):\n"
            "    assert Path(name).read_text(encoding='utf-8') == f'state: {marker}\\n'\n"
            "print('M7_LOCAL_TEST_PASS')\n",
            encoding="utf-8",
        )
        self.commands = ("cat source.txt", "python3 check.py")

    def next_item(self, request):
        outputs = {item.get("call_id"): item.get("output")
                   for item in request["input"]
                   if item["type"] in ("function_call_output", "custom_tool_call_output")}
        if self.calls == 0:
            assert self.marker not in json.dumps(request["input"])
            tools = {tool.get("name") for tool in request.get("tools", [])}
            assert {"exec_command", "apply_patch"} <= tools, f"Missing fixture tools: {tools}"
            return self.command("read-source", self.commands[0])
        if self.calls == 1:
            assert self.marker in json.dumps(outputs.get("read-source")), "Codex did not read source.txt"
            patch = ["*** Begin Patch"]
            for name in ("settings.txt", "notes.txt"):
                patch += [f"*** Update File: {name}", "@@", "-state: pending", f"+state: {self.marker}"]
            return {"type": "custom_tool_call", "name": "apply_patch", "call_id": "edit-files",
                    "input": "\n".join([*patch, "*** End Patch", ""])}
        if self.calls == 2:
            assert "edit-files" in outputs, "Codex did not return the edit result"
            self.check_edits()
            return self.command("run-test", self.commands[1])
        if self.calls == 3:
            assert "M7_LOCAL_TEST_PASS" in json.dumps(outputs.get("run-test")), "Codex did not run check.py"
            return {"type": "message", "role": "assistant", "id": "fixture-reply",
                    "content": [{"type": "output_text", "text": "Both files changed and tests passed."}]}
        raise AssertionError("Unexpected additional model request")

    def command(self, call_id, command):
        return tool_call("exec_command", call_id, cmd=command, workdir=str(self.workspace),
                         sandbox_permissions="require_escalated",
                         justification="Run the specific command in the temporary test folder")

    def check_edits(self):
        for name in ("settings.txt", "notes.txt"):
            assert (self.workspace / name).read_text(encoding="utf-8") == f"state: {self.marker}\n"


def request_handler(model):
    class Handler(BaseHTTPRequestHandler):
        def do_POST(self):
            try:
                assert self.path == "/v1/responses", f"Unexpected route: {self.path}"
                size = int(self.headers["Content-Length"])
                assert 0 < size <= 2 * 1024 * 1024
                request = json.loads(self.rfile.read(size))
                body = reply_stream(model.next_item(request), model.calls)
                model.calls += 1
            except (AssertionError, ValueError, KeyError, TypeError, AttributeError) as error:
                model.error = str(error)
                self.send_error(400, "Unexpected fixture request")
                return
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *_args):
            pass

    return Handler


class AppServer:
    def __init__(self, process):
        self.process = process
        self.messages = queue.Queue()
        self.request_id = 0
        threading.Thread(target=self.read_messages, daemon=True).start()

    def read_messages(self):
        try:
            for line in self.process.stdout:
                self.messages.put(json.loads(line))
        except (ValueError, OSError) as error:
            self.messages.put(error)
        finally:
            self.messages.put(EOFError("Codex app-server closed stdout"))

    def send(self, message):
        self.process.stdin.write(json.dumps(message) + "\n")
        self.process.stdin.flush()

    def receive_until(self, predicate):
        deadline = time.monotonic() + 35
        while time.monotonic() < deadline:
            message = self.messages.get(timeout=max(0, deadline - time.monotonic()))
            if isinstance(message, Exception):
                raise message
            if predicate(message):
                return message
            if message.get("method") == "turn/completed":
                raise AssertionError(f"Codex turn ended before the expected action: {message['params']['turn']}")
            if "id" in message and "method" in message:
                raise AssertionError(f"Unexpected app-server request: {message['method']}")
        raise TimeoutError("Timed out awaiting Codex app-server")

    def request(self, method, params):
        self.request_id += 1
        request_id = self.request_id
        self.send({"id": request_id, "method": method, "params": params})
        reply = self.receive_until(lambda item: item.get("id") == request_id and "method" not in item)
        assert "error" not in reply, f"{method}: {reply.get('error')}"
        return reply["result"]

    def approve(self, method):
        return self.receive_until(lambda item: item.get("method") == method and "id" in item)

    def accept(self, request):
        self.send({"id": request["id"], "result": {"decision": "accept"}})


def run_fixture(app, model):
    workspace = model.workspace
    app.request("initialize", {"clientInfo": {"name": "pragtical_rt_fixture", "version": "0.1"}})
    app.send({"method": "initialized"})
    thread = app.request("thread/start", {"cwd": str(workspace), "sandbox": "read-only",
                                         "approvalPolicy": "on-request"})
    thread_id = thread["thread"]["id"]
    app.request("turn/start", {"threadId": thread_id, "input": [{
        "type": "text", "text": "Read source.txt, update settings.txt and notes.txt, and run check.py.",
        "text_elements": [],
    }]})

    def confirm_command(expected):
        request = app.approve("item/commandExecution/requestApproval")
        params = request["params"]
        assert params["threadId"] == thread_id
        assert Path(params["cwd"]).resolve() == workspace
        # Codex can wrap the command in a shell; approve only the fixed fixture command.
        words = shlex.split(params["command"])
        shell_wrapper = (len(words) == 3 and Path(words[0]).name in {"bash", "sh"}
                         and words[1] in {"-c", "-lc"} and words[2] == expected)
        assert words == shlex.split(expected) or shell_wrapper, params["command"]
        app.accept(request)

    confirm_command(model.commands[0])
    request = app.approve("item/fileChange/requestApproval")
    assert request["params"]["threadId"] == thread_id
    for file in ("settings.txt", "notes.txt"):
        assert (workspace / file).read_text(encoding="utf-8") == "state: pending\n"
    app.accept(request)
    confirm_command(model.commands[1])
    completed = app.receive_until(lambda item: item.get("method") == "turn/completed")
    assert completed["params"]["turn"]["status"] == "completed", completed
    assert model.calls == 4, f"Only {model.calls} fixture requests completed"
    model.check_edits()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("codex", type=Path, help="Path to the official Linux Codex CLI executable")
    args = parser.parse_args()
    codex = args.codex.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="pragtical-m7-", dir=Path.cwd()) as root:
        root = Path(root).resolve()
        workspace = root / "project"
        workspace.mkdir()
        home = root / "codex"
        home.mkdir()
        sentinel = root / "untouched.txt"
        sentinel.write_text("outside test project\n", encoding="utf-8")
        model = FixtureModel(workspace)
        with ThreadingHTTPServer(("127.0.0.1", 0), request_handler(model)) as server:
            (home / "config.toml").write_text(
                'model = "gpt-5.5"\nmodel_provider = "fixture"\napproval_policy = "on-request"\n'
                'sandbox_mode = "read-only"\n'
                '[features]\ncode_mode = false\nshell_snapshot = false\n'
                '[model_providers.fixture]\nname = "M7 offline fixture"\nwire_api = "responses"\n'
                f'base_url = "http://127.0.0.1:{server.server_port}/v1"\n'
                'supports_websockets = false\nrequest_max_retries = 0\nstream_max_retries = 0\n',
                encoding="utf-8",
            )
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                env = {"PATH": os.defpath, "HOME": str(root), "CODEX_HOME": str(home), "LANG": "C.UTF-8"}
                with (root / "stderr.log").open("w+", encoding="utf-8") as stderr:
                    with subprocess.Popen([codex, "app-server", "--listen", "stdio://"],
                                          cwd=workspace, env=env, stdin=subprocess.PIPE,
                                          stdout=subprocess.PIPE, stderr=stderr, text=True,
                                          encoding="utf-8") as process:
                        try:
                            run_fixture(AppServer(process), model)
                        except (AssertionError, EOFError, TimeoutError, queue.Empty) as error:
                            stderr.seek(0)
                            raise AssertionError(f"{error}\n{model.error or ''}\n{stderr.read()[-3000:]}") from error
                        finally:
                            process.terminate()
                            try:
                                process.wait(timeout=5)
                            except subprocess.TimeoutExpired:
                                process.kill()
                    assert sentinel.read_text(encoding="utf-8") == "outside test project\n"
            finally:
                server.shutdown()
                thread.join(timeout=5)
    print("PASS: Codex read a local file, applied two approved changes and ran the local test.")


if __name__ == "__main__":
    main()
