"""Merges playtest output directories produced in chunks (e.g. one per profile).

Usage: python merge_outputs.py --mode duel --out MERGED DIR [DIR ...]

Chunks must not share a profile, so per-group summaries can be concatenated.
"""

import argparse
import json
import shutil
from pathlib import Path


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", default="duel")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("dirs", type=Path, nargs="+")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "logs").mkdir(exist_ok=True)
    for name in [f"{args.mode}_battles.csv", f"{args.mode}_summary.csv", f"{args.mode}_ammunition.csv"]:
        with open(args.out / name, "w", encoding="utf-8") as merged:
            header_written = False
            for directory in args.dirs:
                source = directory / name
                if not source.exists():
                    continue
                lines = source.read_text(encoding="utf-8").splitlines()
                if not header_written:
                    merged.write(lines[0] + "\n")
                    header_written = True
                merged.writelines(line + "\n" for line in lines[1:])
    groups, battles = [], 0
    for directory in args.dirs:
        summary = directory / f"{args.mode}_summary.json"
        if summary.exists():
            data = json.loads(summary.read_text(encoding="utf-8"))
            groups += data["groups"]
            battles += data["battles"]
        for log in (directory / "logs").glob("*.txt"):
            shutil.copy(log, args.out / "logs" / log.name)
    (args.out / f"{args.mode}_summary.json").write_text(json.dumps({"mode": args.mode, "battles": battles, "groups": groups}, indent=2))
    print(f"Merged {len(args.dirs)} chunks, {battles} battles → {args.out}")


if __name__ == "__main__":
    main()
