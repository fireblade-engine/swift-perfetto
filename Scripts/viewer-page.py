"""Writes Perfetto's viewer as one HTML page that needs no web server and reaches no address outside itself.

usage: viewer-page.py <unpacked perfetto-ui.zip> <start script> <page>

A recording is shown by a copy of the page with this line at its end:
<script type="application/octet-stream" id="recording">BASE64 OF THE RECORDING</script>
"""
import base64
import gzip
import hashlib
import pathlib
import re
import sys

viewer, start, page = map(pathlib.Path, sys.argv[1:])
[version] = [folder for folder in viewer.iterdir() if folder.is_dir()]
# Not used to show a recording: converters for other formats, Chrome's older viewer, pictures of the recording page, and the help of the
# SQL editor (syntaqlite), which is made of Rust libraries whose licenses Perfetto doesn't list.
unused = ("ai_skills/", "traceconv", "syntaqlite-", "assets/syntaqlite-", "assets/catapult", "assets/rec_", "manifest.json", "index.html")


def encoded(data: bytes) -> str:
    return base64.b64encode(data).decode()


files = {}
for file in sorted(version.rglob("*")):
    name = file.relative_to(version).as_posix()
    if file.is_file() and not name.startswith(unused):
        files[name] = file.read_bytes()

# A style sheet can't ask the start script for its fonts.
fonts = re.compile(r"""url\(["']?(?:\./)?(assets/[^)"']+\.woff2)["']?\)""")
style = fonts.sub(lambda font: f"url(data:font/woff2;base64,{encoded(files[font[1]])})", files["frontend.css"].decode())
files["frontend.css"] = f"/* Changed from Perfetto's own file: the fonts are inside. */\n{style}".encode()

script = start.read_text(encoding="utf-8")  # with LF line ends on every system, as the browser computes the hash
policy = "; ".join([
    "default-src 'none'",
    f"script-src 'sha256-{encoded(hashlib.sha256(script.encode()).digest())}' 'wasm-unsafe-eval' blob:",
    "worker-src blob:",
    "style-src 'unsafe-inline' blob:",
    "font-src data:",
    "img-src data: blob:",
    "connect-src data: blob:",
    "form-action 'none'",
    "base-uri 'none'",
])
lines = [
    "<!doctype html>",
    f'<meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="{policy}"><title>Recording</title><body>',
    *(f'<script type="application/gzip" data-name="{name}">{encoded(gzip.compress(data, mtime=0))}</script>' for name, data in files.items()),
    f"<script>{script}</script>",
    "",
]
page.write_bytes("\n".join(lines).encode())
