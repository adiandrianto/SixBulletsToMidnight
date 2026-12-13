"""Validate matched, no-retry campaign batches and write one inventory row per run."""
import csv
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path
from statistics import mean, median


def rows(path):
    with path.open(encoding="utf-8", newline="") as stream:
        yield from csv.DictReader(stream)


def summarize(run, visits):
    end = visits[-1]
    assert len(visits) == int(run["duels"])
    assert all(v["won"] for v in visits[:-1])
    assert end["won"] == (run["result"] == "victory")
    assert end["owned"] == int(run["pouch_end"])
    assert sum(len(v["ammo"]) for v in visits) == int(run["ammo_bought"])
    for index, v in enumerate(visits, 1):
        assert v["duel"] == index and v["money"] >= 0
        assert 12 <= len(v["packed"]) <= v["capacity"]
        assert len(set(v["worn"])) == len(v["worn"]) <= v["slots"]
        assert v["owned"] - v["owned_before"] == len(v["ammo"])
        assert v["item_cost"] >= 0 and bool(v["item_cost"]) == bool(v["items"])
        if run["shop"] == "expert_strategic":
            if v["ammo"] or v["items"]:
                assert v["money"] >= v["reserve"]
            assert len(v["ammo"]) == len(v["purchases"])
            for p in v["purchases"]:
                assert p["gain"] > 0 and p["packed_delta"] == 1
            assert set(v["items"]) <= set(v["worn"])
    return dict(
        profile=run["profile"], seed=run["seed"], result=run["result"],
        wins=len(visits) - int(not end["won"]), chapter=end["chapter"],
        defeated_by=run["defeat_by"], ammo=int(run["ammo_bought"]),
        ammo_packed=sum(sum(p["packed_delta"] for p in v["purchases"])
                        if "purchases" in v else len(v["packed"]) - len(v["before"])
                        for v in visits),
        ammo_removed=sum((Counter(v["before"]) - Counter(v["packed"])).total() for v in visits),
        offers=sum(bool(v["offer"]) for v in visits),
        items=sum(len(v["items"]) for v in visits),
        equipped=sum(len(set(v["worn"]) - set(v["worn_before"])) for v in visits),
        removed=sum(len(set(v["worn_before"]) - set(v["worn"])) for v in visits),
        fights_with_items=sum(bool(v["worn"]) for v in visits),
        item_cost=sum(v["item_cost"] for v in visits),
        ammo_cost=int(run["money_on_ammo"]), heal_cost=int(run["money_on_healing"]),
        hp_mean=run["hp_entering_mean"], money=end["money_after"],
        owned=end["owned"], reserve=end["owned"] - len(end["packed"]),
        packed=end["packed"], worn=end["worn"])


def main(root, batches):
    groups = defaultdict(dict)
    files = [root / batch / "run_runs.csv" for batch in batches]
    for folder in files or sorted(root.glob("*/run_runs.csv")):
        visits = defaultdict(list)
        with (folder.parent / "visits.jsonl").open(encoding="utf-8") as stream:
            for line in stream:
                v = json.loads(line)
                visits[v["profile"], v["seed"]].append(v)
        battles = list(rows(folder.parent / "run_battles.csv"))
        assert len(battles) == sum(map(len, visits.values()))
        for b in battles:
            assert not any(int(b[k]) for k in ("timeout", "stuck", "invalid_actions", "invariant_failures"))
            assert int(b["won"]) or int(b["hp_end"]) <= 0
        for run in rows(folder):
            name, seed = run["profile"], int(run["seed"])
            assert seed not in groups[name]
            groups[name][seed] = summarize(run, visits.pop((name, seed)))
        assert not visits
    assert len(groups) == 3
    seeds = next(iter(groups.values())).keys()
    result = []
    for name, group in groups.items():
        assert group.keys() == seeds
        result.extend(group.values())
        wins = [r["wins"] for r in group.values()]
        print(name, len(group), "cleared", sum(r["result"] == "victory" for r in group.values()),
              "mean/median", mean(wins), median(wins))
        print("Totals", {k: sum(r[k] for r in group.values()) for k in
              ("ammo", "ammo_packed", "items", "item_cost", "ammo_cost", "heal_cost", "fights_with_items")})
        print("Reached chapters", [sum(r["chapter"] >= f"chapter_{n:02}" for r in group.values())
                                   for n in range(1, 7)])
        print("Final boss",
              sum(r["defeated_by"] == "final_undertaker" for r in group.values()), "deaths")
    expert = groups["expert/balanced/tricks/heal_and_ammo"]
    strategic = groups["expert/balanced/tricks/expert_strategic"]
    differences = [strategic[k]["wins"] - expert[k]["wins"] for k in seeds]
    print("Strategic farther / tied / shorter", sum(d > 0 for d in differences),
          differences.count(0), sum(d < 0 for d in differences))
    with (root / "comparison.csv").open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(result[0]))
        writer.writeheader()
        writer.writerows(result)


if __name__ == "__main__":
    main(Path(sys.argv[1]), sys.argv[2:])
