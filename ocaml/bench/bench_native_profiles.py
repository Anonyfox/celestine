"""Compare the same native ephemeris worker built with different Dune profiles.

Pass label=worker pairs. Each persistent worker reports its own elapsed time.
Cold calls use J2000 TT in separate processes, and include a process-wall metric.
"""

import argparse
from contextlib import ExitStack
from math import isclose, isfinite
from pathlib import Path
from statistics import median
import subprocess
from time import perf_counter_ns


def check_scores(scores):
    if not all(isfinite(x) and isclose(x, scores[0], rel_tol=0, abs_tol=1e-7) for x in scores):
        raise ValueError(f"Native results differ between profiles: {scores}")


def parse_response(line):
    wall, cpu, score = map(float, line.split())
    return wall, cpu, score


def warm(worker, body, speed, count):
    worker.stdin.write(f"{body} {speed} {count}\n")
    worker.stdin.flush()
    wall, _, score = parse_response(worker.stdout.readline())
    return wall, score / count


def cold(path, body, speed):
    start = perf_counter_ns()
    run = subprocess.run([path], input=f"Cold{body} {speed}\n", capture_output=True, text=True, check=True)
    total = (perf_counter_ns() - start) / 1e6
    wall, _, score = parse_response(run.stdout)
    return wall, total, score


def run(builds, bodies):
    labels = list(builds)
    n = len(labels)
    rounds = 2 * n * ((8 + n - 1) // n)
    with ExitStack() as stack:
        workers = [stack.enter_context(subprocess.Popen(
            [builds[label]], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
        )) for label in labels]
        # Close stdin before Popen.__exit__ waits for the worker.
        for worker in workers:
            stack.callback(worker.stdin.close)
        for body in bodies:
            for speed in ["false", "true"]:
                counts = []
                for worker in workers:
                    count = 512
                    warm(worker, body, speed, count)
                    while warm(worker, body, speed, count)[0] < 20:
                        count *= 2
                    counts.append(count)
                elapsed = [[] for _ in workers]
                first = [[] for _ in workers]
                process_wall = [[] for _ in workers]
                for r in range(rounds):
                    order = [(r + (k if r % (2 * n) < n else -k)) % n for k in range(n)]
                    scores = []
                    for i in order:
                        wall, score = warm(workers[i], body, speed, counts[i])
                        elapsed[i].append(wall * 1000 / counts[i])
                        scores.append(score)
                    check_scores(scores)
                    scores = []
                    for i in reversed(order):
                        wall, total, score = cold(builds[labels[i]], body, speed)
                        first[i].append(wall)
                        process_wall[i].append(total)
                        scores.append(score)
                    check_scores(scores)
                for i, label in enumerate(labels):
                    print(body, speed, label, f"{median(elapsed[i]):.3f}",
                          f"{median(first[i]):.3f}", f"{median(process_wall[i]):.3f}", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bodies", nargs="+", choices=["Neptune", "Ten", "Catalog"],
                        default=["Neptune", "Ten", "Catalog"])
    parser.add_argument("builds", nargs="+", help="profile=path to native ephemeris worker")
    args = parser.parse_args()
    builds = {label: str(Path(path).resolve()) for label, path in (a.split("=", 1) for a in args.builds)}
    if len(builds) < 2:
        parser.error("Pass at least two distinct profile labels")
    print("Body speed profile warm_us first_ms process_ms")
    run(builds, args.bodies)
