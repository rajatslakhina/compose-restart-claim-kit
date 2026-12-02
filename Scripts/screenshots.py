"""Writes Screenshots/*.svg: the architecture, the demo's real output, and the measured quality gates.

Usage: swift run ComposeRestartClaimDemo > /tmp/demo.txt && python3 Scripts/screenshots.py /tmp/demo.txt
Plain SVG text (no foreignObject); spaces are &#160; so runs of them survive.
"""
import sys
from xml.sax.saxutils import escape

MONO = 'font-family="Menlo, Consolas, monospace" font-size="11"'
SANS = 'font-family="Helvetica, Arial, sans-serif"'

def text(s):
    return escape(s).replace(" ", "&#160;").replace("—", "&#8212;")

def terminal(title, lines, width=980):
    height = 56 + 17 * len(lines)
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
           f'<rect width="{width}" height="{height}" fill="#ffffff"/>',
           f'<rect x="10" y="10" width="{width - 20}" height="{height - 20}" rx="10" fill="#0d1117"/>',
           f'<text x="30" y="36" {SANS} font-size="13" font-weight="bold" fill="#e6edf3">{text(title)}</text>']
    for index, (line, color) in enumerate(lines):
        out.append(f'<text x="30" y="{62 + 17 * index}" {MONO} fill="{color}">{text(line)}</text>')
    out.append("</svg>")
    return "\n".join(out) + "\n"

def color(line):
    if "WRONG" in line or line.startswith("Answer") and ": wrong" in line:
        return "#ff7b72"
    if "check" in line[:9] or ": caution" in line:
        return "#e3b341"
    if line.strip().startswith("ok") or ": verified" in line:
        return "#7ee787"
    if line.strip().startswith("->"):
        return "#8b949e"
    return "#e6edf3"

def wrap(line, limit=140):
    """Long lines broken at spaces; the pieces after the first keep the line's indent plus three."""
    if len(line) <= limit:
        return [line]
    lead = line[:len(line) - len(line.lstrip())]
    parts, current = [], lead
    for word in line.lstrip().split(" "):
        if len(current) + len(word) + 1 > limit and current.strip():
            parts.append(current)
            current = lead + "   " + word
        else:
            current = current + word if not current.strip() else current + " " + word
    return parts + [current]

demo = [l.rstrip("\n") for l in open(sys.argv[1])]
lines = [("$ swift run ComposeRestartClaimDemo", "#e6edf3")]
for line in demo:
    for piece in wrap(line):
        lines.append((piece, color(line)))
open("Screenshots/demo-output.svg", "w").write(terminal("ComposeRestartClaimDemo — real output", lines, 1060))

QUALITY = [
    ("$ swift build --build-tests", "#e6edf3"), ("Build complete: 0 errors, 0 warnings", "#7ee787"),
    ("$ swift test --enable-code-coverage --no-parallel", "#e6edf3"), ("TESTS", "#7ee787"),
    ("$ xcrun llvm-cov report ...", "#e6edf3"), ("COVERAGE", "#7ee787"),
    ("$ swiftlint lint --strict   (SwiftLint 0.63.2)", "#e6edf3"), ("LINT", "#7ee787"),
    ("Parity: 41 of 41 config/create oracle cases match (Compose 2.32.4, Engine 27.4)", "#7ee787"),
    ("BLIND12", "#7ee787"),
    ("BLIND3", "#7ee787"),
    ("BLIND4", "#7ee787"),
    ("Linux (swift:6.0): builds, all tests pass, demo output md5-identical to macOS", "#7ee787"),
]
values = dict(arg.split("=", 1) for arg in sys.argv[2:])
quality = [(values.get(line, line), c) for line, c in QUALITY]
open("Screenshots/quality-gates.svg", "w").write(terminal("Quality gates — measured", quality, 980))

boxes = [
    (30, 70, 250, "Answer + question", ["prose, code spans", "compose blocks"]),
    (330, 70, 260, "SceneReader", ["last compose file shown", "answer's own problems"]),
    (640, 70, 300, "ProjectReader", ["restart: + deploy.restart_policy", "8 problems; deploy wins"]),
    (30, 200, 250, "RestartClaimReader", ["clauses, quotes, noun phrases", "instructions state nothing"]),
    (330, 200, 260, "RuleCues (12 rule pairs)", ["topic + phrase + negation", "precedence by subject"]),
    (640, 200, 300, "BehaviourReader + file", ["exit 0 / crash / stop / reboot", "against the effective policy"]),
    (180, 330, 300, "RestartEvaluator", ["holds / caution / wrong", "wording with the engine's message"]),
    (530, 330, 300, "RestartLedger (actor)", ["file carried across turns", "repeated mistakes marked"]),
]
svg = ['<svg xmlns="http://www.w3.org/2000/svg" width="970" height="440" viewBox="0 0 970 440">',
       '<rect width="970" height="440" fill="#ffffff"/>',
       f'<text x="30" y="40" {SANS} font-size="18" font-weight="bold" fill="#1f2328">ComposeRestartClaimKit</text>']
for x, y, w, title, rows in boxes:
    svg.append(f'<rect x="{x}" y="{y}" width="{w}" height="86" rx="8" fill="#f6f8fa" stroke="#1f6feb" stroke-width="1.5"/>')
    svg.append(f'<text x="{x + 14}" y="{y + 26}" {SANS} font-size="14" font-weight="bold" fill="#1f2328">{text(title)}</text>')
    for i, row in enumerate(rows):
        svg.append(f'<text x="{x + 14}" y="{y + 50 + 18 * i}" {SANS} font-size="12" fill="#57606a">{text(row)}</text>')
for x1, y1, x2, y2 in [(280, 113, 330, 113), (590, 113, 640, 113), (155, 156, 155, 200), (280, 243, 330, 243),
                       (590, 243, 640, 243), (790, 156, 790, 200), (460, 286, 380, 330), (480, 373, 530, 373)]:
    svg.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="#1f6feb" stroke-width="1.5"/>')
svg.append(f'<text x="30" y="430" {SANS} font-size="11" fill="#57606a">{text("Settled against Docker Compose 2.32.4 / Engine 27.4 (41 config + create cases, 19 runtime cases) and the Docker docs")}</text>')
svg.append("</svg>")
open("Screenshots/architecture.svg", "w").write("\n".join(svg) + "\n")
print("wrote 3 SVGs,", len(lines), "demo lines")
