"""Reproduce the 0.9.7 Lua comparison from the repository root, CSV on stdout."""
import csv
import os
from pathlib import Path
import statistics
import subprocess
import sys
import tempfile

BASE = "f609f554fa3f1dbf206260ef37287ebd74e6a3d8"
RUNTIME = ("client/actors.lua", "client/combat_tactics.lua", "modules/options.lua")
HARNESS = ("tests/combat_benchmark.lua", "tests/support/combat_world.lua")


def benchmark(directory):
    output = subprocess.check_output(
        [os.environ.get("LUA", "lua5.1"), HARNESS[0]], cwd=directory, text=True
    )
    for line in output.splitlines():
        count, _, _, p95, _, _, rays, _, _, events = line.split()
        yield int(count), float(p95), float(rays), int(events)


def main():
    timings = {}
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(("run", "version", "npc", "lua_p95_ms",
                     "mean_isLineOfSightClear_calls_per_tick", "server_events"))
    with tempfile.TemporaryDirectory() as folder:
        for name in RUNTIME + HARNESS:
            dest = Path(folder, name)
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(Path(name).read_bytes() if name in HARNESS else
                             subprocess.check_output(["git", "show", f"{BASE}:{name}"]))
        for run in range(1, 6):
            for version, directory in ((BASE[:7], folder), ("0.9.7", ".")):
                results = list(benchmark(directory))
                assert [r[0] for r in results] == [20, 50, 100]
                for n, p95, rays, events in results:
                    timings.setdefault((n, version), []).append(p95)
                    writer.writerow((run, version, n, f"{p95:.3f}", rays, events))
    for (n, version), samples in sorted(timings.items()):
        print(f"{n} NPC {version} median p95 {statistics.median(samples):.3f} ms",
              file=sys.stderr)


if __name__ == "__main__":
    main()
