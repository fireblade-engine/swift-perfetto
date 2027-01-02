#!/usr/bin/env bash
# Puts what reads the recordings into build/trace_processor_shell_<Family>/: Perfetto's query program, and its viewer as one
# page that opens without a web server. Both are of the same Perfetto release as the library. The Linux program is built
# from its source, the others are Google's.
#   usage: package-tools.sh apple|linux|windows   (after compile.sh)
set -euo pipefail
case "${1:?usage: package-tools.sh apple|linux|windows}" in
  apple) out=build/trace_processor_shell_Apple triple=arm64-apple-macosx folder=mac-arm64 program=trace_processor_shell ;;
  linux) out=build/trace_processor_shell_Linux triple=x86_64-unknown-linux-gnu program=trace_processor_shell ;;
  windows) out=build/trace_processor_shell_Windows triple=x86_64-unknown-windows-msvc folder=windows-amd64 program=trace_processor_shell.exe ;;
  *) echo "unknown family '$1'" >&2; exit 1 ;;
esac
rm -rf "$out"; mkdir -p "$out/$triple" "$out/runtime"
if [ "$1" = linux ]; then
  bash Scripts/build-query-program.sh "$out/$triple/$program"
else
  bash Scripts/fetch-release-file.sh "$folder.zip" .upstream/tools
  cp ".upstream/tools/$folder/$program" "$out/$triple/"
fi
chmod +x "$out/$triple/$program"
bash Scripts/fetch-release-file.sh perfetto-ui.zip .upstream/viewer
python3 -I Scripts/viewer-page.py .upstream/viewer Scripts/viewer-page.js "$out/runtime/trace_viewer.html"
bash Scripts/check-viewer-licenses.sh .upstream/viewer LICENSES/trace_viewer.txt upstream.json
echo "packaged $out"
