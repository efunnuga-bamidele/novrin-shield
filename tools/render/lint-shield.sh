#!/usr/bin/env bash
# qmllint over the Novrin Shield plasmoid's QML, with a count per file and per kind of warning, to
# compare a change against a baseline. Dev only: not packaged, not run by CI.
#
# Usage: tools/render/lint-shield.sh [JSON]   (JSON: where qmllint's full report goes)
#
# The qmllint is the container's (Qt 6.4, qt6-declarative-dev-tools, /usr/lib/qt6/bin); the KDE
# modules (Kirigami, Plasma) are the host's Qt 6.11 ones under /run/host. 6.4 reads 6.11's qmltypes
# only in part: those warnings are counted apart as "import (Qt version skew)", and Timer and
# Connections then go unresolved.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "${HERE}/../.." && pwd)"
UI="${REPO}/linux/plasmoid/org.novrin.shield/contents/ui"
QMLLINT="${QMLLINT:-/usr/lib/qt6/bin/qmllint}"
WORK="${REPO}/.scratch/render"
JSON="${1:-${WORK}/qmllint.json}"
[[ -x "${QMLLINT}" ]] || { echo "lint-shield: no ${QMLLINT}; in the container: sudo apt-get install qt6-declarative-dev-tools" >&2; exit 1; }

# Only org.kde from the host: QtQuick and the rest stay the container's, which qmllint 6.4 reads.
mkdir -p "${WORK}/lint-imports/org"
ln -sfn /run/host/usr/lib64/qt6/qml/org/kde "${WORK}/lint-imports/org/kde"
(cd "${UI}" && "${QMLLINT}" -I "${WORK}/lint-imports" --json "${JSON}" main.qml FullView.qml kit/*.qml >/dev/null 2>&1) || true

python3 - "${JSON}" <<'PY'
import collections, json, sys
report = json.load(open(sys.argv[1], encoding="utf-8"))
per_file, per_kind, per_type = collections.Counter(), collections.Counter(), collections.Counter()
for f in report["files"]:
    name = f["filename"].rsplit("/", 1)[-1]
    for w in f["warnings"]:
        m = w["message"]
        kind = ("import (Qt version skew)" if "Warnings occurred while importing" in m or ".qmltypes:" in m
                else m.split('"')[0].strip()[:50])
        per_file[name] += 1; per_kind[kind] += 1; per_type[w["type"]] += 1
print("qmllint: " + ", ".join(f"{n} {t}" for t, n in sorted(per_type.items())) if per_type else "qmllint: clean")
for name, n in sorted(per_file.items()): print(f"  {n:4} {name}")
for kind, n in per_kind.most_common(): print(f"  {n:4} {kind}")
PY
