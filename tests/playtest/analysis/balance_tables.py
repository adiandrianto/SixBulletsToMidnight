"""Builds the balance-report tables from playtest CSV output.

Usage: python balance_tables.py --duel DIR [--run DIR] --out report_tables.md

Every table is computed from the per-battle / per-run CSVs written by
playtest_runner.gd, so the report can be regenerated after any rerun.
"""

import argparse
import math
from pathlib import Path

import pandas as pd

SKILLS = ["random", "beginner", "intermediate", "expert"]
STYLES = ["aggressive", "defensive", "combo", "balanced"]
# Combo columns come from the CSV (combo_<id>), so this follows the game's combos.
COMBOS: dict[str, str] = {}


def wilson(wins: float, n: float) -> tuple[float, float]:
    if n == 0:
        return 0.0, 0.0
    z, p = 1.96, wins / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    m = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return c - m, c + m


def pct(x: float) -> str:
    return "–" if x != x else f"{100 * x:.1f}%"


def md(df: pd.DataFrame) -> str:
    return df.to_markdown(index=False) if hasattr(df, "to_markdown") else df.to_string(index=False)


def table(frame: pd.DataFrame) -> str:
    cols = list(frame.columns)
    lines = ["| " + " | ".join(str(c) for c in cols) + " |", "|" + "---|" * len(cols)]
    for _, row in frame.iterrows():
        lines.append("| " + " | ".join(str(row[c]) for c in cols) + " |")
    return "\n".join(lines)


def duel_tables(directory: Path) -> list[str]:
    b = pd.read_csv(directory / "duel_battles.csv")
    COMBOS.clear()
    COMBOS.update({c[len("combo_"):]: c[len("combo_"):] for c in b.columns if c.startswith("combo_")})
    b["tricks"] = b["tricks"].astype(str).str.lower() == "true"
    b["style"] = b["personality"]
    out = [f"# Duel baseline tables\n\n{len(b):,} simulated battles · {b['encounter'].nunique()} encounters · "
           f"{b['profile'].nunique()} player profiles\n"]
    regular = b[b["encounter"] != "showdown"]

    # 1. Win rate by skill × personality (Tricks on), all solo encounters.
    out.append("## 1. Win rate by skill × personality (Tricks used, 15 solo encounters)\n")
    on = regular[regular["tricks"]]
    rows = []
    for skill in SKILLS:
        row = {"skill": skill}
        for style in (["none"] if skill == "random" else STYLES):
            g = on[(on["skill"] == skill) & (on["style"] == style)]
            row[style if skill != "random" else "aggressive"] = pct(g["won"].mean()) if len(g) else ""
        rows.append(row)
    out.append(table(pd.DataFrame(rows).fillna("")) + "\n\n(Random has no personality; shown in the first column.)\n")

    # 2. Tricks vs no Tricks.
    out.append("## 2. How much Tricks help (solo encounters)\n")
    rows = []
    for (skill, style), g in regular.groupby(["skill", "style"]):
        with_t, without = g[g["tricks"]], g[~g["tricks"]]
        w1, w0 = with_t["won"].mean(), without["won"].mean()
        lo1, hi1 = wilson(with_t["won"].sum(), len(with_t))
        lo0, hi0 = wilson(without["won"].sum(), len(without))
        rows.append({"skill": skill, "personality": style, "win with Tricks": pct(w1), "win without": pct(w0),
                     "Δ win (pp)": f"{100 * (w1 - w0):+.1f}", "significant": "yes" if lo1 > hi0 or lo0 > hi1 else "no",
                     "Tricks/battle": f"{with_t['tricks_used'].mean():.2f}",
                     "combos/battle Δ": f"{with_t['combos'].mean() - without['combos'].mean():+.2f}",
                     "turns Δ": f"{with_t['turns'].mean() - without['turns'].mean():+.2f}",
                     "HP left on win Δ": f"{with_t[with_t['won'] == 1]['hp_end'].mean() - without[without['won'] == 1]['hp_end'].mean():+.1f}"})
    order = {s: i for i, s in enumerate(SKILLS)}
    frame = pd.DataFrame(rows).sort_values(["skill", "personality"], key=lambda c: c.map(order) if c.name == "skill" else c)
    out.append(table(frame) + "\n")

    # 2b. Trick usage mix.
    trick_cols = [c for c in b.columns if c.startswith("trick_")]
    mix = on.groupby("skill")[trick_cols].mean().reindex(SKILLS).round(2)
    mix.columns = [c.replace("trick_", "") for c in mix.columns]
    out.append("### Trick usage per battle (Tricks on)\n")
    out.append(table(mix.reset_index()) + "\n")

    # 3. Combos.
    out.append("## 3. Combos by skill × personality (Tricks on, solo encounters)\n")
    rows = []
    for skill in SKILLS:
        for style in (["none"] if skill == "random" else STYLES):
            g = on[(on["skill"] == skill) & (on["style"] == style)]
            row = {"skill": skill, "personality": style, "combos/battle": f"{g['combos'].mean():.2f}",
                   "combos/turn": f"{(g['combos'] / g['turns']).mean():.3f}"}
            for cid, name in COMBOS.items():
                row[name] = f"{(g[f'combo_{cid}'] / g['turns']).mean():.3f}"
            rows.append(row)
    out.append("Per-turn activation rate of each combo (a value of 0.10 means once every ten volleys).\n")
    out.append(table(pd.DataFrame(rows)) + "\n")

    out.append("### Combos per turn in wins vs losses (expert & intermediate, Tricks on)\n")
    sk = on[on["skill"].isin(["intermediate", "expert"])]
    rows = []
    for won, g in sk.groupby("won"):
        rows.append({"result": "win" if won else "loss", "battles": len(g), "combos/turn": f"{(g['combos'] / g['turns']).mean():.3f}",
                     "misfires/turn": f"{(g['misfires'] / g['turns']).mean():.3f}"})
    out.append(table(pd.DataFrame(rows)) + "\n")

    # 4. Encounter difficulty & skill expression.
    out.append("## 4. Encounter difficulty (balanced personality, Tricks on) and skill expression\n")
    bal = b[(b["tricks"]) & (b["style"].isin(["balanced", "none"]))]
    rows = []
    for enc, g in bal.groupby("encounter"):
        r = {s: (g[g["skill"] == s]["won"].mean() if (g["skill"] == s).any() else float("nan")) for s in SKILLS}
        exp = g[g["skill"] == "expert"]
        rows.append({"encounter": enc, **{s: pct(r[s]) for s in SKILLS}, "expert − random (pp)": f"{100 * (r['expert'] - r['random']):+.1f}",
                     "expert turns (median)": f"{exp['turns'].median():.0f}",
                     "expert HP left on win": f"{exp[exp['won'] == 1]['hp_end'].mean():.1f}"})
    frame = pd.DataFrame(rows)
    frame["_sort"] = pd.to_numeric(frame["beginner"].str.rstrip("%"), errors="coerce")
    out.append(table(frame.sort_values("_sort", ascending=False).drop(columns="_sort")) + "\n")

    # 5. Damage, block, TP economy.
    out.append("## 5. Damage, block, healing and TP per battle (Tricks on, solo)\n")
    rows = []
    for skill in SKILLS:
        for style in (["none"] if skill == "random" else STYLES):
            g = on[(on["skill"] == skill) & (on["style"] == style)]
            t = g["turns"]
            rows.append({"skill": skill, "personality": style, "turns (mean/median/p90)": f"{t.mean():.1f}/{t.median():.0f}/{t.quantile(0.9):.0f}",
                         "dealt/turn": f"{(g['damage_dealt'] / t).mean():.1f}", "taken/turn": f"{(g['damage_received'] / t).mean():.1f}",
                         "blocked/turn": f"{(g['player_blocked'] / t).mean():.1f}", "healed/turn": f"{(g['healed'] / t).mean():.2f}",
                         "TP regen/volley/spent per turn": f"{(g['tp_regen'] / t).mean():.2f}/{(g['tp_volley'] / t).mean():.2f}/{(g['tp_spent'] / t).mean():.2f}",
                         "misfires/turn": f"{(g['misfires'] / t).mean():.2f}"})
    out.append(table(pd.DataFrame(rows)) + "\n")

    # 6. Death causes.
    out.append("## 6. Death causes (all losses, Tricks on)\n")
    losses = b[(b["won"] == 0) & (b["tricks"])].copy()
    losses["kind"] = losses["death_cause"].astype(str).str.split(":").str[0]
    out.append(table((losses.groupby(["skill", "kind"]).size().unstack(fill_value=0).reindex(SKILLS).fillna(0).astype(int)).reset_index()) + "\n")
    top = losses["death_cause"].value_counts().head(12).reset_index()
    top.columns = ["cause", "losses"]
    out.append("Most common killing blows:\n\n" + table(top) + "\n")

    # 7. Ammunition.
    ammo = pd.read_csv(directory / "duel_ammunition.csv")
    ammo["skill"] = ammo["profile"].str.split("/").str[0]
    out.append("## 7. Ammunition output per round fired (expert, all profiles pooled)\n")
    a = ammo[ammo["skill"] == "expert"].groupby(["bullet", "category"])[["fired", "golden", "damage", "block", "healing", "tp", "status_stacks"]].sum()
    for col in ["damage", "block", "healing", "tp", "status_stacks"]:
        a[col + "/fire"] = (a[col] / a["fired"]).round(2)
    a["golden %"] = (100 * a["golden"] / a["fired"]).round(1)
    out.append(table(a[["fired", "golden %", "damage/fire", "block/fire", "healing/fire", "tp/fire", "status_stacks/fire"]].reset_index()) + "\n")

    # 8. Aggressive vs defensive.
    out.append("## 8. Defensive vs aggressive play (Tricks on, solo)\n")
    rows = []
    for skill in ["beginner", "intermediate", "expert"]:
        for style in ["aggressive", "defensive"]:
            g = on[(on["skill"] == skill) & (on["style"] == style)]
            rows.append({"skill": skill, "personality": style, "win": pct(g["won"].mean()), "turns": f"{g['turns'].mean():.1f}",
                         "taken/battle": f"{g['damage_received'].mean():.1f}", "blocked/battle": f"{g['player_blocked'].mean():.1f}",
                         "HP left on win": f"{g[g['won'] == 1]['hp_end'].mean():.1f}"})
    out.append(table(pd.DataFrame(rows)) + "\n")

    # 9. Health checks.
    out.append("## 9. Framework health\n")
    out.append(f"- Timeouts (>100 turns): {int(b['timeout'].sum())}\n- Stalls: {int(b['stuck'].sum())}\n"
               f"- Invalid bot actions: {int(b['invalid_actions'].sum())}\n- Battles with invariant failures: {int((b['invariant_failures'] > 0).sum())}\n")
    return out


def run_tables(directory: Path) -> list[str]:
    r = pd.read_csv(directory / "run_runs.csv")
    r["tricks"] = r["tricks"].astype(str).str.lower() == "true"
    r["won"] = (r["result"] == "victory").astype(int)
    out = [f"# Bounty-run tables\n\n{len(r):,} complete runs through RunManager\n",
           "## 10. Shop policy × skill × Tricks\n"]
    rows = []
    for (skill, tricks, shop), g in r.groupby(["skill", "tricks", "shop"]):
        lo, hi = wilson(g["won"].sum(), len(g))
        rows.append({"skill": skill, "tricks": "on" if tricks else "off", "shop policy": shop, "runs": len(g),
                     "run win": pct(g["won"].mean()), "95% CI": f"{pct(lo)}–{pct(hi)}", "reached showdown": pct(g["reached_showdown"].mean()),
                     "avg stage": f"{g['stage_reached'].mean():.2f}", "HP entering fights": f"{g['hp_entering_mean'].mean():.1f}",
                     "lowest HP entering": f"{g['hp_entering_min'].mean():.1f}", "heals": f"{g['heals_bought'].mean():.2f}",
                     "HP bought": f"{g['hp_bought'].mean():.1f}", "rounds bought": f"{g['ammo_bought'].mean():.2f}",
                     "favors earned": f"{g['favors_earned'].mean():.1f}"})
    order = {s: i for i, s in enumerate(SKILLS)}
    frame = pd.DataFrame(rows)
    frame["_o"] = frame["skill"].map(order)
    out.append(table(frame.sort_values(["_o", "tricks", "shop policy"]).drop(columns="_o")) + "\n")
    out.append("## 11. Where runs end\n")
    d = r[r["won"] == 0]
    if len(d):
        t = d.groupby(["skill", "defeat_by"]).size().unstack(fill_value=0)
        out.append(table(t.reset_index()) + "\n")
    rb = directory / "run_battles.csv"
    if rb.exists():
        b = pd.read_csv(rb)
        b["kind"] = b["encounter"]
        out.append("## 12. Fights inside runs: win rate by encounter and skill\n")
        t = b.groupby(["encounter", "skill"])["won"].mean().unstack().reindex(columns=[s for s in SKILLS if s in b["skill"].unique()])
        out.append(table((t * 100).round(1).astype(str).add("%").reset_index()) + "\n")
    return out


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--duel", type=Path)
    parser.add_argument("--run", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    parts: list[str] = []
    if args.duel:
        parts += duel_tables(args.duel)
    if args.run:
        parts += run_tables(args.run)
    args.out.write_text("\n".join(parts), encoding="utf-8")
    print(f"Wrote {args.out}")


if __name__ == "__main__":
    main()
