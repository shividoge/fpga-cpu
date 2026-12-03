"""Render the end of the test program (the int8 dot product) from build/wave.vcd
to docs/dot4_wave.svg with WaveDrom.

Run: make wave-svg   (needs: pip install wavedrom)
"""
import json
import sys
from pathlib import Path

import wavedrom

OPS = {0: "NOP", 1: "ADD", 2: "SUB", 3: "MUL", 4: "LI", 5: "DOT4", 6: "LHI", 15: "HALT"}
SIGNALS = {  # VCD name under tb_cpu.dut -> (label, formatter)
    "pc": ("pc", str),
    "op": ("op", lambda v: OPS.get(v, "?")),
    "a": ("a", lambda v: f"{v:08x}"),
    "b": ("b", lambda v: f"{v:08x}"),
    "y": ("ALU y", lambda v: str(v - (1 << 32) if v >> 31 else v)),
    "regs[15]": ("r15", lambda v: str(v - (1 << 32) if v >> 31 else v)),
}
FIRST_PC, LAST_PC = 18, 22  # from the last LHI through HALT


def parse_vcd(path):
    """Return {signal name: [(time, value), ...]} for the signals we draw."""
    ids, changes, scope, t = {}, {}, [], 0
    for line in Path(path).read_text().splitlines():
        tok = line.split()
        if not tok:
            continue
        if tok[0] == "$scope":
            scope.append(tok[2])
        elif tok[0] == "$upscope":
            scope.pop()
        elif tok[0] == "$var" and scope[-1] in ("dut", "u_rf"):
            name = tok[4]  # e.g. "pc" or "regs[15]"; tok[5] is the bit range
            if name in SIGNALS or name == "clk":
                ids.setdefault(tok[3], name)
        elif tok[0].startswith("#"):
            t = int(tok[0][1:])
        elif tok[0].startswith("b") and len(tok) == 2 and tok[1] in ids:
            changes.setdefault(ids[tok[1]], []).append((t, int(tok[0][1:], 2)))
        elif tok[0][0] in "01" and tok[0][1:] in ids:
            changes.setdefault(ids[tok[0][1:]], []).append((t, int(tok[0][0])))
    return changes


def value_at(series, t):
    v = 0
    for time, val in series:
        if time > t:
            break
        v = val
    return v


def main(vcd="build/wave.vcd", out="docs/dot4_wave.svg"):
    ch = parse_vcd(vcd)
    # Sample mid-cycle (on falling clock edges), when every combinational value has settled.
    samples = [t for t, v in ch["clk"] if v == 0 and t > 0]
    cycles = [t for t in samples if FIRST_PC <= value_at(ch["pc"], t) <= LAST_PC]
    lanes = [{"name": "clk", "wave": "p" + "." * (len(cycles) - 1)}]
    for key, (label, fmt) in SIGNALS.items():
        wave, data, prev = "", [], None
        for t in cycles:
            text = fmt(value_at(ch[key], t))
            wave += "." if text == prev else "="
            if text != prev:
                data.append(text)
            prev = text
        lanes.append({"name": label, "wave": wave, "data": data})
    wavedrom.render(json.dumps({"signal": lanes, "config": {"hscale": 2},
                                "head": {"text": "int8 dot product: DOT4, DOT4, ADD -> r15 = 60"}})).saveas(out)
    # White background so the black lines stay visible in GitHub's dark mode.
    svg = Path(out).read_text()
    end = svg.index(">", svg.index("<svg")) + 1
    Path(out).write_text(svg[:end] + '<rect width="100%" height="100%" fill="white"/>' + svg[end:])
    print(f"wrote {out}")


if __name__ == "__main__":
    main(*sys.argv[1:])
