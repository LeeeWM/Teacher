param(
    [Parameter(Position = 0)]
    [ValidateSet('check', 'serve')]
    [string]$Action = 'check',
    [ValidateRange(1, 65535)]
    [int]$Port = 8000
)

$ErrorActionPreference = 'Stop'
$python = Join-Path $PSScriptRoot '.venv\Scripts\python.exe'
if (-not (Test-Path -LiteralPath $python -PathType Leaf)) {
    throw "Project virtual environment not found: $python"
}

# Configure only the child process. The caller's directory and environment stay intact.
@'
import os
import sqlite3
import subprocess
import sys
import tempfile
from contextlib import closing
from pathlib import Path

root = Path(sys.argv[1])
action = sys.argv[2]
port = int(sys.argv[3])
os.chdir(root)
sys.path.insert(0, str(root))
scripts = Path(sys.executable).parent
os.environ["PATH"] = str(scripts) + os.pathsep + os.environ.get("PATH", "")

if action == "serve":
    import uvicorn
    print(f"Open http://127.0.0.1:{port}/ in your browser. Press Ctrl+C to stop.")
    uvicorn.run("server.app:app", host="127.0.0.1", port=port)
    sys.exit(0)

checks = root / ".dev" / "checks"
checks.mkdir(parents=True, exist_ok=True)
run = Path(tempfile.mkdtemp(prefix="run-", dir=checks))
scratch = run / "tmp"
scratch.mkdir()
print(f"Isolated check directory: {run}")
for name in list(os.environ):
    if name.startswith(("LUMEN_", "HK_", "LLM_", "TTS_", "OPENAI_", "ANTHROPIC_",
                        "DEEPSEEK_", "MINIMAX_", "PYTEST_")):
        del os.environ[name]
# Upstream fixtures replace HK_OUTPUT_ROOT. A canonical LUMEN_OUTPUT_ROOT
# would override the fixture, leak state between tests, and invalidate results.
os.environ.update(HK_OUTPUT_ROOT=str(run / "smoke"), TTS_ENGINE="silent",
                  TEMP=str(scratch), TMP=str(scratch), TMPDIR=str(scratch))
tempfile.tempdir = str(scratch)
print("[1/3] Dependencies, writable SQLite database, ffmpeg, Edge word-boundary option")
import edge_tts
import fastapi
import httpx
import multipart
import openai
import pymupdf
import pytest
import uvicorn

with closing(sqlite3.connect(run / "probe.sqlite")) as conn:
    conn.execute("CREATE TABLE probe(value TEXT)")
    conn.execute("INSERT INTO probe VALUES ('ok')")
    conn.commit()
with closing(sqlite3.connect(run / "probe.sqlite")) as conn:
    assert conn.execute("SELECT value FROM probe").fetchone() == ("ok",)
print("SQLite", sqlite3.sqlite_version)
ffmpeg = scripts / "ffmpeg.exe"
result = subprocess.run([str(ffmpeg), "-version"], capture_output=True, check=True)
print(result.stdout.splitlines()[0].decode("utf-8", errors="replace"))
speech = edge_tts.Communicate("test", "zh-CN-XiaoxiaoNeural", boundary="WordBoundary")
assert speech.tts_config.boundary == "WordBoundary"
print("Edge accepts WordBoundary; no speech request sent.")

print("[2/3] Local FastAPI classroom and bundled demo")
from fastapi.testclient import TestClient
from server import app as classroom

assert classroom.llm is None and classroom.tts.name == "silent"
assert Path(classroom.OUTPUT_ROOT) == run / "smoke"
with TestClient(classroom.app) as client:
    client.get("/").raise_for_status()
    catalog = client.get("/api/v1/courses")
    catalog.raise_for_status()
    assert any(row["course_id"] == "course_demo" for row in catalog.json()["courses"])
    course = client.get("/api/v1/courses/course_demo")
    course.raise_for_status()
    assert course.json()["course_id"] == "course_demo"
    session = client.get("/api/v1/courses/course_demo/sessions/sess_1")
    session.raise_for_status()
    assert session.json()["actions"]
print("Opened course_demo and its first session.")

print("[3/3] Full upstream pytest suite")
os.environ["HK_OUTPUT_ROOT"] = str(run / "suite")
result = subprocess.run([sys.executable, "-E", "-s", "-B", "-X", "utf8", "-m", "pytest",
                         "-q", "-ra", "--basetemp", str(run / "pytest"),
                         "-o", "cache_dir=" + str(run / "cache"), "tests"])
sys.exit(result.returncode)
'@ | & $python -I -B -X utf8 -u - $PSScriptRoot $Action $Port
exit $LASTEXITCODE
