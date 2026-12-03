"""cocotb testbench for the ALU: drives the RTL from Python and checks it
against a reference model written independently of the SystemVerilog.

Run: make cocotb   (or: .venv/bin/pytest tb/cocotb)
"""
import random
from pathlib import Path

import cocotb
from cocotb.triggers import Timer

ADD, SUB, MUL, DOT4 = 0, 1, 2, 3
MASK = 0xFFFF_FFFF


def int8(x):
    return x - 256 if x & 0x80 else x


def model(op, a, b):
    if op == ADD:
        return (a + b) & MASK
    if op == SUB:
        return (a - b) & MASK
    if op == MUL:
        return (a * b) & MASK
    lanes = range(4)
    return sum(int8((a >> 8 * i) & 0xFF) * int8((b >> 8 * i) & 0xFF) for i in lanes) & MASK


async def check(dut, op, a, b):
    dut.op.value, dut.a.value, dut.b.value = op, a, b
    await Timer(1, unit="ns")
    want = model(op, a, b)
    got = int(dut.y.value)
    assert got == want, f"op={op} a={a:08x} b={b:08x}: got {got:08x}, want {want:08x}"
    assert int(dut.zero.value) == (want == 0)


@cocotb.test()
async def dot4_worked_examples(dut):
    """DOT4 cases with answers worked out by hand."""
    for a, b, want in [
        (0x0102_0304, 0x0101_0101, 10),
        (0x8080_8080, 0x8080_8080, 65536),           # 4 * (-128 * -128)
        (0xFFFF_FFFF, 0x0202_0202, -8 & MASK),       # 4 * (-1 * 2)
        (0x7F80_0000, 0x7F7F_0000, -127 & MASK),     # 127*127 - 128*127
    ]:
        dut.op.value, dut.a.value, dut.b.value = DOT4, a, b
        await Timer(1, unit="ns")
        assert int(dut.y.value) == want, f"DOT4 {a:08x}.{b:08x} = {int(dut.y.value):08x}"


@cocotb.test()
async def random_vectors(dut):
    """10,000 random operations against the Python model."""
    rng = random.Random(1234)
    for _ in range(10_000):
        await check(dut, rng.randrange(4), rng.getrandbits(32), rng.getrandbits(32))


def test_alu_cocotb():
    """pytest entry point: builds the ALU with Verilator and runs the tests above."""
    from cocotb_tools.runner import get_runner

    root = Path(__file__).resolve().parents[2]
    runner = get_runner("verilator")
    runner.build(
        sources=[root / "rtl/cpu_pkg.sv", root / "rtl/alu.sv"],
        hdl_toplevel="alu",
        build_dir=root / "build/cocotb",
        build_args=["-Wno-fatal"],
    )
    runner.test(hdl_toplevel="alu", test_module="test_alu", test_dir=Path(__file__).parent)
