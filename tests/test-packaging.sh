#!/usr/bin/env bash
# Static checks of the RPM's file lists, without building it: the spec's %files entries for the
# plasmoid, packaging/files-expected.txt and the widget's tree in linux/plasmoid list the same
# files, and every directory of that tree has its %dir line.
# Usage: bash tests/test-packaging.sh
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="${HERE}/.."
pass=0; fail=0
result() {  # result DESCRIPTION STATUS
    if [[ "$2" -eq 0 ]]; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi
}

python3 - "${REPO}" <<'PY'
import pathlib, re, sys
repo = pathlib.Path(sys.argv[1])
tree_root = repo / "linux/plasmoid/org.novrin.shield"
spec = (repo / "packaging/novrin-shield.spec").read_text(encoding="utf-8")
files = spec[spec.index("\n%files\n"):spec.index("\n%changelog")]
spec_files = {l[len("%{plasmoiddir}/"):] for l in files.splitlines() if l.startswith("%{plasmoiddir}/")}
spec_dirs = {l[len("%dir %{plasmoiddir}"):].lstrip("/") for l in files.splitlines() if l.startswith("%dir %{plasmoiddir}")}
P = "/usr/share/plasma/plasmoids/org.novrin.shield/"
expected = {}
for l in (repo / "packaging/files-expected.txt").read_text(encoding="utf-8").splitlines():
    mode, path = l.split(" ", 1)
    if path.startswith(P): expected[path[len(P):]] = mode
tree = {str(p.relative_to(tree_root)) for p in tree_root.rglob("*") if p.is_file()}
tree_dirs = {""} | {str(p.relative_to(tree_root)) for p in tree_root.rglob("*") if p.is_dir()}
bad = []
for name, a, b in (("spec %files", spec_files, tree), ("files-expected.txt", set(expected), tree)):
    for f in sorted(b - a): bad.append(f"{name} lacks {f}")
    for f in sorted(a - b): bad.append(f"{name} lists {f}, not in the tree")
for f, mode in sorted(expected.items()):
    if mode != "0644": bad.append(f"files-expected.txt: {f} mode {mode}, want 0644")
for d in sorted(tree_dirs - spec_dirs): bad.append(f"spec lacks %dir %{{plasmoiddir}}/{d}".rstrip("/"))
for b in bad: print("   ", b)
sys.exit(1 if bad else 0)
PY
result "packaging: the spec's %files, files-expected.txt and the plasmoid tree list the same files and directories" $?

echo "${pass} passed, ${fail} failed"
[[ ${fail} -eq 0 ]]
