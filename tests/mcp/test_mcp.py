#!/usr/bin/env python3
"""End-to-end MCP JSON-RPC 2.0 (2026-07-28) regression & path-sandbox verification."""
import json
import os
import subprocess
import sys

META = {
    "io.modelcontextprotocol/protocolVersion": "2026-07-28",
    "io.modelcontextprotocol/clientCapabilities": {},
}


def rpc(proc, req_id, method, params=None):
    p = dict(params or {})
    p.setdefault("_meta", META)
    msg = {"jsonrpc": "2.0", "id": req_id, "method": method, "params": p}
    proc.stdin.write(json.dumps(msg) + "\n")
    proc.stdin.flush()
    while True:
        resp_line = proc.stdout.readline()
        if not resp_line:
            raise RuntimeError(f"EOF waiting for response to {method}")
        resp_line = resp_line.strip()
        if not resp_line:
            continue
        data = json.loads(resp_line)
        if data.get("id") == req_id:
            return data


def main() -> int:
    root_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
    mcp_bin = os.path.join(root_dir, "_build", "native", "debug", "build", "cmd", "mcp", "mcp.exe")
    if not os.path.exists(mcp_bin):
        print(f"MCP binary not found at {mcp_bin}", file=sys.stderr)
        return 1

    proc = subprocess.Popen(
        [mcp_bin, "--root", root_dir, "--transport", "stdio"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    try:
        tools = rpc(proc, 1, "tools/list", {})
        names = {t["name"] for t in tools["result"]["tools"]}
        expected = {
            "repo_map",
            "find_symbol_refs",
            "call_hierarchy",
            "symbol_outline",
            "notify_file_changed",
            "index_status",
        }
        assert expected.issubset(names), f"Missing tools: {expected - names}"

        st = rpc(proc, 2, "tools/call", {"name": "index_status", "arguments": {}})
        st_payload = st["result"]["structuredContent"]
        assert st_payload["active_files"] >= 10, f"Unexpected file count: {st_payload}"

        rmap = rpc(
            proc,
            3,
            "tools/call",
            {
                "name": "repo_map",
                "arguments": {"focus_files": ["src/ppr/csr.mbt"], "max_tokens": 1024},
            },
        )
        assert 0 < rmap["result"]["structuredContent"]["used_tokens"] <= 1024

        refs = rpc(
            proc,
            4,
            "tools/call",
            {"name": "find_symbol_refs", "arguments": {"symbol_query": "CompiledCsr"}},
        )
        assert len(refs["result"]["structuredContent"]["definitions"]) >= 1

        outline = rpc(
            proc,
            5,
            "tools/call",
            {"name": "symbol_outline", "arguments": {"relative_path": "src/ppr/csr.mbt"}},
        )
        assert len(outline["result"]["structuredContent"]["definitions"]) >= 3

        notify = rpc(
            proc,
            6,
            "tools/call",
            {"name": "notify_file_changed", "arguments": {"relative_path": "src/ppr/csr.mbt"}},
        )
        assert notify["result"]["structuredContent"]["status"] == "reindexed"

        bad = rpc(
            proc,
            7,
            "tools/call",
            {"name": "symbol_outline", "arguments": {"relative_path": "../../etc/passwd"}},
        )
        assert bad["result"].get("isError") is True, f"Path escape was not blocked: {bad}"

        res_stats = rpc(proc, 8, "resources/read", {"uri": "scip://workspace/stats"})
        assert "active_files" in res_stats["result"]["contents"][0]["text"]

        prompt = rpc(
            proc,
            9,
            "prompts/get",
            {"name": "task_context_pack", "arguments": {"focus_files": "src/ppr/csr.mbt"}},
        )
        assert "Relevant repository outline" in prompt["result"]["messages"][0]["content"]["text"]

        print(
            f"MCP E2E PASS: active_files={st_payload['active_files']}, "
            f"defined_symbols={st_payload['defined_symbols']}, "
            f"reindexed_epoch={notify['result']['structuredContent']['epoch']}"
        )
        return 0
    finally:
        proc.terminate()
        proc.wait(timeout=5)


if __name__ == "__main__":
    sys.exit(main())
