"""Run the Godot import, regression suites, and the main-scene smoke check."""

import argparse
from pathlib import Path
import subprocess
import tempfile


SUITES = {
    "revolvers": "Revolver failures: 0",
    "objectives": "Objective failures: 0",
    "round_feedback": "Round feedback failures: 0",
    "enemy_sprites": "Enemy sprite failures: 0",
    "combat_polish": "Combat polish failures: 0",
    "enemy_roster": "Enemy roster failures: 0",
    "enemy_intents": "checks, 0 failures",
    "trinkets": "Trinket failures: 0",
    "starting_tricks": "Starting Trick failures: 0",
    "starting_pouch": "Starting pouch failures: 0",
    "ammunition_unlocks": "Ammunition unlock failures: 0",
    "hideout": "Hideout failures: 0",
    "campaign": "Campaign failures: 0",
    "block_feedback": "Block feedback failures: 0",
    "bullet_prefab": "Bullet prefab: 0 failures",
    "trick_prefab": "Trick prefab failures: 0",
    "reserve_prefab": "Reserve prefab failures: 0",
    "foundation": "Foundation check true",
    "targeting": "Targeting check true",
    "chamber_clicks": "checks, 0 failures",
    "golden_chamber": "checks, 0 failures",
    "combos": "Combo check true",
    "volley_ui": "checks, 0 failures",
    "volley_tracker": "checks, 0 failures",
    "catalogue": "Catalogue and enemy failures: 0",
    "combat_rules": "checks, 0 failures",
    "ui_inputs": "checks, 0 failures",
    "hit_feedback": "Hit feedback failures: 0",
    "turn_pacing": "Turn pacing failures: 0",
    "progression": "Progression and launch scene failures: 0",
    "full_run": "Full run invariants:",
    "rule_changes": "checks, 0 failures",
    "multi_enemy": "checks, 0 failures",
}
PROJECT = Path(__file__).resolve().parents[1]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot", help="Godot 4.7 executable")
    binary = parser.parse_args().godot
    logs = Path(tempfile.mkdtemp(prefix="bounty-tests-"))
    print(f"Validation logs: {logs}", flush=True)

    def run(name: str, args: list[str], marker: str = "") -> None:
        log = logs / f"{name}.log"
        result = subprocess.run(
            [binary, "--headless", "--path", str(PROJECT), "--log-file", str(log), *args],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120,
        )
        output = result.stdout.decode("utf-8", errors="replace")
        for line in output.splitlines():
            if line == "ERROR: Failed to read the root certificate store.":
                continue  # Known offline Windows sandbox diagnostic.
            if line.startswith("ERROR:") and line.endswith("resources still in use at exit (run with --verbose for details)."):
                continue  # Exit-time leak report from test scripts quitting with live objects; not a gameplay error.
            if "SCRIPT ERROR" in line or line.startswith("ERROR:"):
                raise SystemExit(f"{name}: {line}\n{output}")
        if result.returncode or marker not in output:
            raise SystemExit(f"{name} failed\n{output}")
        print(f"PASS {name}", flush=True)

    run("import", ["--import"])
    run("enemy_actions", ["res://tests/enemy_actions.tscn"], "Enemy action failures: 0")
    run('shot_delay', ['res://tests/shot_delay.tscn', '--fixed-fps', '60'], 'Per-bullet shot delay: PASS')
    for phase in ("prepare", "restart"):
        run(f"mode_saves_{phase}", ["res://tests/mode_saves.tscn", "--", phase, str(logs / "modes.json")], "Mode save failures: 0")
    for suite in ("economy", "doctor", "gunsmith"):
        run(suite, [f"res://tests/{suite}.tscn", "--fixed-fps", "60", "--quit-after", "1500"], f"{suite.capitalize()} failures: 0")
    run("bounty_board", ["res://tests/bounty_board.tscn"], "Bounty board failures: 0")
    run("lieutenants", ["res://tests/lieutenants.tscn"], "Lieutenant failures: 0")
    run("rewards", ["res://tests/rewards.tscn"], "checks, 0 failures")
    run("group_bounties", ["res://tests/group_bounties.tscn"], "checks, 0 failures")
    run("elite_art", ["res://tests/elite_art.tscn"], "checks, 0 failures")
    run("retry_help", ["res://tests/retry_help.tscn"], "checks, 0 failures")
    run("scene_tint", ["res://tests/scene_tint.tscn"], "checks, 0 failures")
    run("hideout_cabin", ["res://tests/hideout_cabin.tscn"], "checks, 0 failures")
    run("finale", ["res://tests/finale.tscn"], "checks, 0 failures")
    run("gunsmith_engraving", ["res://tests/gunsmith_engraving.tscn"], "checks, 0 failures")
    run("status_caps", ["res://tests/status_caps.tscn"], "checks, 0 failures")
    run("pouch_capacity", ["res://tests/pouch_capacity.tscn"], "Pouch capacity:")
    if "checks, 0 failures" not in (logs / "pouch_capacity.log").read_text(errors="replace"):
        raise SystemExit("pouch_capacity reported failures")
    run("collection_unlocks", ["res://tests/collection_unlocks.tscn"], "Collection unlocks:")
    if "checks, 0 failures" not in (logs / "collection_unlocks.log").read_text(errors="replace"):
        raise SystemExit("collection_unlocks reported failures")
    run("end_to_end", ["res://tests/end_to_end.tscn"], "End to end:")
    if "checks, 0 failures" not in (logs / "end_to_end.log").read_text(errors="replace"):
        raise SystemExit("end_to_end reported failures")
    run("menu_ui", ["res://tests/menu_ui.tscn"], "Menu UI:")
    if "checks, 0 failures" not in (logs / "menu_ui.log").read_text(errors="replace"):
        raise SystemExit("menu_ui reported failures")
    run("last_stand", ["res://tests/last_stand.tscn"], "Last Stand:")
    if "checks, 0 failures" not in (logs / "last_stand.log").read_text(errors="replace"):
        raise SystemExit("last_stand reported failures")
    run("story_campaign", ["res://tests/story_campaign.tscn"], "Story campaign:")
    if "checks, 0 failures" not in (logs / "story_campaign.log").read_text(errors="replace"):
        raise SystemExit("story_campaign reported failures")
    run("hunter_xp", ["res://tests/hunter_xp.tscn"], "Hunter XP:")
    if "checks, 0 failures" not in (logs / "hunter_xp.log").read_text(errors="replace"):
        raise SystemExit("hunter_xp reported failures")
    for suite, marker in SUITES.items():
        frames = {"turn_pacing": "6600", "combat_polish": "1500", "full_run": "1800"}.get(suite, "600")
        # Turn pacing measures wall time; accelerated fixed steps invalidate it.
        timing = "--max-fps" if suite in ("turn_pacing", "combat_polish") else "--fixed-fps"
        # Hosted in a scene: Godot 4.7 has no autoloads under --script.
        run(suite, ["res://tests/script_host.tscn", timing, "60", "--quit-after", frames, "--", f"res://tests/{suite}.gd"], marker)
    # Scene-launched suites: autoloads (UiSfx, Music) exist only when a scene runs.
    run("group_targeting", ["res://tests/group_targeting.tscn"], "Group targeting:")
    if "checks, 0 failures" not in (logs / "group_targeting.log").read_text(errors="replace"):
        raise SystemExit("group_targeting reported failures")
    run("jam_rules", ["res://tests/jam_rules.tscn"], "Jam rules:")
    if "checks, 0 failures" not in (logs / "jam_rules.log").read_text(errors="replace"):
        raise SystemExit("jam_rules reported failures")
    run("combo_lab", ["res://tests/combo_lab.tscn"], "Combo lab:")
    if "checks, 0 failures" not in (logs / "combo_lab.log").read_text(errors="replace"):
        raise SystemExit("combo_lab reported failures")
    # Playtest framework: launched through its scene so autoloads exist.
    run("playtest_smoke", ["res://tests/playtest/playtest_runner.tscn", "--", "--mode", "smoke"], "Playtest smoke:")
    if "checks, 0 failures" not in (logs / "playtest_smoke.log").read_text(errors="replace"):
        raise SystemExit("playtest_smoke reported failures")
    run("boss_unlock_banner", ["res://tests/boss_unlock_banner.tscn", "--fixed-fps", "60", "--quit-after", "1800"], "checks, 0 failures")
    run("new_tricks", ["res://tests/new_tricks.tscn"], "New tricks:")
    if "checks, 0 failures" not in (logs / "new_tricks.log").read_text(errors="replace"):
        raise SystemExit("new_tricks reported failures")
    run("chapter_intro", ["res://tests/chapter_intro.tscn", "--fixed-fps", "60", "--quit-after", "3000"], "Chapter intro:")
    if "checks, 0 failures" not in (logs / "chapter_intro.log").read_text(errors="replace"):
        raise SystemExit("chapter_intro reported failures")
    run("campaign_tutorial", ["res://tests/campaign_tutorial.tscn", "--fixed-fps", "60", "--quit-after", "6000"], "Campaign tutorial:")
    if "checks, 0 failures" not in (logs / "campaign_tutorial.log").read_text(errors="replace"):
        raise SystemExit("campaign_tutorial reported failures")
    run("combo_discovery", ["res://tests/combo_discovery.tscn"], "Combo discovery checks:")
    if "0 failures" not in (logs / "combo_discovery.log").read_text(errors="replace"):
        raise SystemExit("combo discovery reported failures")
    run("ammo_feedback", ["res://tests/ammo_feedback.tscn"], "Ammo feedback:")
    if "checks, 0 failures" not in (logs / "ammo_feedback.log").read_text(errors="replace"):
        raise SystemExit("ammo_feedback reported failures")
    run("bullet_card", ["res://tests/bullet_card.tscn"], "Bullet card:")
    if "checks, 0 failures" not in (logs / "bullet_card.log").read_text(errors="replace"):
        raise SystemExit("bullet_card reported failures")
    run("launch", ["res://tests/script_host.tscn", "--fixed-fps", "60", "--quit-after", "180", "--", "res://tests/launch.gd"])


if __name__ == "__main__":
    main()
