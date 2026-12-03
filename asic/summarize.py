"""Print the headline numbers of a LibreLane run as a Markdown table.

Usage: python asic/summarize.py asic/runs/<tag>
"""
import json
import sys
from pathlib import Path

ROWS = [  # (label, metrics.json key)
    ("Die area (um^2)", "design__die__area"),
    ("Core area (um^2)", "design__core__area"),
    ("Standard cells", "design__instance__count__stdcell"),
    ("Worst setup slack (ns)", "timing__setup__ws"),
    ("Worst hold slack (ns)", "timing__hold__ws"),
    ("Setup violations", "timing__setup_vio__count"),
    ("Total power (W)", "power__total"),
    ("DRC errors (Magic)", "magic__drc_error__count"),
    ("LVS errors", "design__lvs_error__count"),
]

metrics_file = Path(sys.argv[1]) / "final" / "metrics.json"
if not metrics_file.exists():
    print(f"No {metrics_file}: the flow did not finish. See flow.log in the artifacts.")
    sys.exit(0)
m = json.loads(metrics_file.read_text())
print("| Metric | Value |\n|---|---|")
for label, key in ROWS:
    print(f"| {label} | {m.get(key, 'n/a')} |")
