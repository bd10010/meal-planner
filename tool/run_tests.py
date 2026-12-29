"""Runs every test, in three parts at once: python tool/run_tests.py

Each test file is in exactly one part. Flutter's own --total-shards splits by
test, so every shard compiles every file: three times the work (L-314).
Logs: scratch/tests/. The parts are balanced by the last run's times.
Exit code 0 only when every part finished and nothing failed.
"""
import collections
import json
import pathlib
import subprocess
import sys
import time

PARTS = 3
LIMIT = 540  # seconds for a part; a hang shows up as "unfinished" below
sys.stdout.reconfigure(encoding="utf-8")
root = pathlib.Path(__file__).resolve().parent.parent
logs = root / "scratch" / "tests"
logs.mkdir(parents=True, exist_ok=True)


def read(log):
    """A log's tests by id (file, name, started), how each ended, and whether it finished."""
    suites, tests, ended, finished = {}, {}, {}, False
    for line in log.open(encoding="utf-8"):
        try:
            e = json.loads(line)
        except ValueError:
            continue  # cut off mid-line
        if e["type"] == "suite":
            path = e["suite"]["path"].replace("\\", "/")
            suites[e["suite"]["id"]] = "test/" + path.split("/test/")[-1]
        elif e["type"] == "testStart":
            t = e["test"]
            tests[t["id"]] = (suites.get(t["suiteID"], "?"), t["name"], e["time"])
        elif e["type"] == "testDone":
            ended[e["testID"]] = e
        elif e["type"] == "done":
            finished = True
    return tests, ended, finished


files = sorted(p.relative_to(root).as_posix() for p in (root / "test").rglob("*_test.dart"))
seconds = collections.Counter()
for log in logs.glob("part*.json"):
    tests, ended, _ = read(log)
    for i, (file, name, at) in tests.items():
        if i in ended and not name.startswith("loading"):
            seconds[file] += (ended[i]["time"] - at) / 1000
    log.unlink()

parts, load = [[] for _ in range(PARTS)], [0.0] * PARTS
for file in sorted(files, key=lambda f: -seconds[f]):
    i = load.index(min(load))
    parts[i].append(file)
    load[i] += seconds[file] + 4  # and its compiling
assert sorted(sum(parts, [])) == files

start, running = time.time(), []
for i, part in enumerate(parts):
    if i:
        time.sleep(12)  # started together they collide (L-308)
    out = (logs / f"part{i}.txt").open("w", encoding="utf-8")
    command = ["flutter", "test", "--no-pub", "-j", "3", "-r", "failures-only"]
    command += ["--file-reporter", f"json:scratch/tests/part{i}.json", *sorted(part)]
    p = subprocess.Popen(command, cwd=root, stdout=out, stderr=subprocess.STDOUT, shell=True)
    running.append((p, time.time()))

ok, count, seen = True, collections.Counter(), set()
for i, (p, at) in enumerate(running):
    try:
        code = p.wait(timeout=max(1, LIMIT - (time.time() - at)))
    except subprocess.TimeoutExpired:
        # Its own processes only: other sessions run tests too.
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(p.pid)], capture_output=True)
        code = "time limit"
    log = logs / f"part{i}.json"
    tests, ended, finished = read(log) if log.exists() else ({}, {}, False)
    print(f"part {i}: {len(parts[i])} files, exit {code}, {'finished' if finished else 'NOT FINISHED'}")
    ok &= code == 0 and finished
    for t, (file, name, _) in tests.items():
        seen.add(file)
        if t not in ended:
            print("  unfinished:", file, "|", name)
        elif not ended[t]["hidden"]:
            result = "skipped" if ended[t]["skipped"] else ended[t]["result"]
            count[result] += 1
            if result not in ("success", "skipped"):
                print("  FAILED:", file, "|", name)
missing = [f for f in files if f not in seen]
if missing:
    ok = False
    print("never ran:", *missing)
print(f"{'ALL PASSED' if ok else 'NOT PASSED'}: {dict(count)}, {len(files)} files, {time.time() - start:.0f} s")
sys.exit(0 if ok else 1)
