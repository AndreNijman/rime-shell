#!/usr/bin/env python3
"""Count the exit statuses tests/ci-step.sh left against the steps ci.yml has.

    ci-steps-report.py JOB [WORKFLOW [STATUS_DIR]]

Every step of JOB with `background: true` must have left one, and each must be
0. Prints what each step took and then every step's output in one piece, folded
if it passed and last if it failed: the job's downloaded log mixes the steps
that ran together, and has been seen to miss lines of them. The longest go in
the job's summary.
"""
import glob
import os
import re
import sys


def steps(workflow, job):
    """[(name, id or None, background)] of the job's steps, read by indentation."""
    found, inside = [], False
    for line in open(workflow, encoding="utf-8"):
        if re.match(r"  [\w-]+:\s*$", line):
            inside = line.strip() == job + ":"
        elif inside and (m := re.match(r"      - (\w[\w-]*): *(.*)$", line)):
            found.append({"name": m[2] if m[1] == "name" else "", m[1]: m[2]})
        elif inside and found and (m := re.match(r"        (\w[\w-]*): *(.*)$", line)):
            found[-1][m[1]] = m[2]
    return found


def processor():
    """Hosted runners are not all the same machine, and the slowest take twice as long."""
    with open("/proc/cpuinfo", encoding="utf-8") as f:
        names = [x.split(":", 1)[1].strip() for x in f if x.startswith("model name")]
    return f"{len(names)} x {names[0]}" if names else "processor unknown"


def main(job, workflow=".github/workflows/ci.yml", where=None):
    where = where or os.environ["RUNNER_TEMP"] + "/ci-steps"
    want = {}
    unnamed = 0
    for s in steps(workflow, job):
        # The runner calls a step by its id, or __run, __run_2, __run_3 … in order.
        key = s.get("id")
        if not key and "run" in s:
            unnamed += 1
            key = "__run" if unnamed == 1 else f"__run_{unnamed}"
        if s.get("background") == "true":
            want[key] = s["name"]
    got = {os.path.basename(f)[: -len(".status")]: open(f, encoding="utf-8").read().split()
           for f in glob.glob(where + "/*.status")}
    bad = []
    if not want:
        bad.append(f"{workflow} has no background step in {job}")
    bad += [f"left no exit status: {want[k]}" for k in want if k not in got]
    bad += [f"left a status and is no step of {job}: {k}" for k in got if k not in want]
    bad += [f"exit {got[k][0]}: {want[k]}" for k in want if k in got and got[k][0] != "0"]
    rows = sorted(((float(v[1]), float(v[2]), float(v[3]), want.get(k, k)) for k, v in got.items()), reverse=True)
    print("   ran     cpu  waited  step")
    for r in rows:
        print("%6.1f  %6.1f  %6.1f  %s" % r)
    total = f"{len(got)} of {len(want)} steps reported; {sum(r[0] for r in rows):.0f} s of steps, {sum(r[1] for r in rows):.0f} s of processor time"
    total += f"; {processor()}"
    print(total)
    for b in bad:
        print("FAIL " + b)
    failed = {k for k in want if k not in got or got[k][0] != "0"}
    for k in sorted(want, key=lambda k: k in failed):
        if not os.path.exists(f"{where}/{k}.log"):
            continue
        print(("\n" if k in failed else "::group::") + "===== " + want[k])
        # What a suite printed is not for the runner to act on a second time.
        print("::stop-commands::ci-steps-report")
        print(open(f"{where}/{k}.log", encoding="utf-8", errors="replace").read())
        print("::ci-steps-report::")
        if k not in failed:
            print("::endgroup::")
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as f:
            f.write(f"\n{total}\n\n" + "".join(f"- **{b}**\n" for b in bad))
            f.write("\n| ran (s) | processor (s) | step |\n|--:|--:|---|\n")
            f.writelines("| %.1f | %.1f | %s |\n" % (r[0], r[1], r[3]) for r in rows[:20])
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
