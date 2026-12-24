#!/usr/bin/env python3
"""Run every standalone read-only verifier against live xOne 5051 and summarize results.

Usage: python3 verifiers/verify_all.py [rpc_url]
Uses only the Python 3 standard library. Exit code is non-zero if any verifier fails.
"""
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"

VERIFIERS = [
    ("Wave 2 (+ Wave 1 lean contracts)", "verify_5051_wave2.py"),
    ("Wave 3", "verify_5051_wave3.py"),
    ("Wave 4", "verify_5051_wave4.py"),
    ("Hegota EIP-7851 / EIP-8151 probe", "verify_5051_hegota_7851_8151.py"),
    ("Wave 5", "verify_5051_wave5.py"),
    ("Wave 6", "verify_5051_wave6.py"),
    ("Wave 7", "verify_5051_wave7.py"),
    ("Wave 8", "verify_5051_wave8.py"),
    ("Wave 9", "verify_5051_wave9.py"),
    ("Wave 10", "verify_5051_wave10.py"),
    ("Wave 11", "verify_5051_wave11.py"),
    ("Wave 12", "verify_5051_wave12.py"),
    ("Wave 13", "verify_5051_wave13.py"),
    ("Wave 14", "verify_5051_wave14.py"),
    ("Wave 15", "verify_5051_wave15.py"),
    ("Wave 16", "verify_5051_wave16.py"),
    ("Wave 17", "verify_5051_wave17.py"),
    ("Wave 18", "verify_5051_wave18.py"),
    ("Wave 19", "verify_5051_wave19.py"),
    ("Wave 20", "verify_5051_wave20.py"),
    ("Wave 21", "verify_5051_wave21.py"),
    ("Wave 22", "verify_5051_wave22.py"),
    ("PQ v0.5 0x0101 + 0x009b", "verify_5051_pq_v05_0101_009b.py"),
    ("Wave 23", "verify_5051_wave23.py"),
    ("Wave 24", "verify_5051_wave24.py"),
    ("Wave 25", "verify_5051_wave25.py"),
    ("Wave 26", "verify_5051_wave26.py"),
    ("Wave 27", "verify_5051_wave27.py"),
    ("Wave 28", "verify_5051_wave28.py"),
    ("Wave 29", "verify_5051_wave29.py"),
    ("Wave 30", "verify_5051_wave30.py"),
    ("Wave 31", "verify_5051_wave31.py"),
]

SUMMARY_RE = re.compile(r"(?:SUMMARY:\s*|RESULT:\s*|=== SUMMARY:\s*|Summary:\s*)?(\d+)\s*/\s*(\d+)\s*(?:PASS|checks passed)", re.I)


def parse_counts(text):
    passed = total = None
    for line in text.splitlines():
        if re.search(r"summary|result:|checks passed", line, re.I):
            m = re.search(r"(\d+)\s*/\s*(\d+)", line)
            if m:
                passed, total = int(m.group(1)), int(m.group(2))
    if total is None:
        p = len(re.findall(r"^\s*\[?PASS\]?", text, re.M))
        f = len(re.findall(r"^\s*\[?FAIL\]?", text, re.M))
        passed, total = p, p + f
    return passed, total


def main():
    rows = []
    all_ok = True
    for label, script in VERIFIERS:
        path = HERE / script
        proc = subprocess.run([sys.executable, str(path), RPC], capture_output=True, text=True, timeout=900)
        out = proc.stdout + proc.stderr
        passed, total = parse_counts(out)
        ok = proc.returncode == 0 and total > 0 and passed == total
        all_ok = all_ok and ok
        rows.append((label, script, passed, total, proc.returncode, ok))
        print("=" * 78)
        print(f"## {label}: {script}  (exit {proc.returncode})")
        print("=" * 78)
        print(out.rstrip())
        print()

    print("=" * 78)
    print(f"verify_all summary against {RPC}")
    print("=" * 78)
    tp = tt = 0
    for label, script, passed, total, rc, ok in rows:
        tp += passed
        tt += total
        print(f"{'PASS' if ok else 'FAIL'}  {label:<34} {script:<34} {passed}/{total}  exit={rc}")
    print("-" * 78)
    print(f"TOTAL: {tp}/{tt} checks passed across {len(rows)} verifiers -> {'ALL PASS' if all_ok and tp == tt else 'FAILURES PRESENT'}")
    sys.exit(0 if (all_ok and tp == tt) else 1)


if __name__ == "__main__":
    main()
