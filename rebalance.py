"""Apply a balance config to the project, always starting from the pristine snapshot.
usage: rebalance.py config.json"""
import json, re, os, sys, shutil, glob
ROOT = "/home/claude/game/SixBulletsToMidnight-new_balance"
PRI = "/home/claude/pristine"
TYPES = {"attack":0,"block":1,"poison":2,"heal":3,"counter":4,"jam":5,"burn":6}
BOSS_CH = {"grave_rider":1,"sister_mercy":2,"laughing_jackal":3,"marshal_of_ash":4,"pale_deputy":5,"final_undertaker":6}
ACT = re.compile(r'\[ext_resource type="Resource"(?: uid="[^"]*")? path="res://data/enemy_actions/([a-z]+)_(\d+)(?:x(\d+))?\.tres" id="([^"]+)"\]')

def chapter_of(rel):
    m = re.match(r'enemies/chapter (\d)/', rel)
    if m: return int(m.group(1))
    if rel.startswith("enemies/escorts/"): return 3
    m = re.match(r'bosses/([a-z_]+)/', rel)
    return BOSS_CH[m.group(1)]

def ensure_action(kind, n, hits):
    name = f"{kind}_{n}" + (f"x{hits}" if hits > 1 else "")
    path = f"{ROOT}/data/enemy_actions/{name}.tres"
    if not os.path.exists(path):
        label = f"{kind.capitalize()} {n}" + (f" x{hits}" if hits > 1 else "")
        open(path, "w").write(f'[gd_resource type="Resource" script_class="EnemyAction" format=3]\n\n'
            f'[ext_resource type="Script" path="res://data/enemy_actions/enemy_action.gd" id="1"]\n\n'
            f'[resource]\nresource_name = "{label}"\nscript = ExtResource("1")\naction_type = {TYPES[kind]}\namount = {n}\nhits = {hits}\n')
    return name

def rnd(x): return int(x + 0.5)

def apply(cfg):
    # restore pristine enemy data + bullets
    for d in ["enemies", "bosses", "bullets", "combos"]:
        shutil.rmtree(f"{ROOT}/data/{d}"); shutil.copytree(f"{PRI}/{d}", f"{ROOT}/data/{d}")
    report = []
    for f in sorted(glob.glob(f"{ROOT}/data/enemies/**/*.tres", recursive=True) + glob.glob(f"{ROOT}/data/bosses/**/*.tres", recursive=True)):
        t = open(f).read()
        if 'script_class="EnemyDefinition"' not in t[:200]: continue
        rel = os.path.relpath(f, f"{ROOT}/data")
        ch = chapter_of(rel)
        tier = int((re.search(r'^tier = (\d)', t, re.M) or [0, 0])[1])
        c = dict(cfg.get("default", {}))
        c.update(cfg.get("chapters", {}).get(str(ch), {}))
        c.update(cfg.get("tiers", {}).get(f"{ch}.{tier}", {}))
        key = os.path.splitext(os.path.basename(f))[0]
        ov = cfg.get("enemies", {}).get(key, {})
        hpm = c.get("hp", 1.0) * ov.get("hp_mult", 1.0)
        atm = c.get("atk", 1.0) * ov.get("atk_mult", 1.0)
        supm = c.get("support", hpm)  # block/heal scale with hp by default
        def sub_act(m):
            kind, n, hits, rid = m.group(1), int(m.group(2)), int(m.group(3) or 1), m.group(4)
            if kind in ("attack", "counter"): n2 = max(1, rnd(n * atm))
            elif kind in ("block", "heal"): n2 = max(1, rnd(n * supm))
            else: n2 = n
            n2 = ov.get("map", {}).get(f"{kind}_{n}", n2)
            if n2 == n: return m.group(0)
            name = ensure_action(kind, n2, hits)
            return f'[ext_resource type="Resource" path="res://data/enemy_actions/{name}.tres" id="{rid}"]'
        t = ACT.sub(sub_act, t)
        hp0 = int(re.search(r'^max_hp = (\d+)', t, re.M).group(1))
        hp1 = ov.get("hp", max(1, rnd(hp0 * hpm)))
        t = re.sub(r'^max_hp = \d+', f"max_hp = {hp1}", t, flags=re.M)
        if "lowbonus" in ov:
            t = re.sub(r'^low_health_attack_bonus = \d+', f"low_health_attack_bonus = {ov['lowbonus']}", t, flags=re.M)
        else:
            t = re.sub(r'^low_health_attack_bonus = (\d+)', lambda m: f"low_health_attack_bonus = {rnd(int(m.group(1)) * atm)}", t, flags=re.M)
        open(f, "w").write(t)
    # bullets: {"attack.tres": {"amount": 4, "secondary": ..}}
    for name, props in cfg.get("bullets", {}).items():
        p = f"{ROOT}/data/bullets/{name}"
        t = open(p).read()
        head, res = t.split("\n[resource]\n", 1)
        for k, v in props.items():
            if re.search(rf'^{k} = ', res, re.M): res = re.sub(rf'^{k} = .*$', f"{k} = {v}", res, flags=re.M)
            else: res = f"{k} = {v}\n" + res
        t = head + "\n[resource]\n" + res
        open(p, "w").write(t)
    for name, props in cfg.get("combos", {}).items():
        p = f"{ROOT}/data/combos/{name}"
        t = open(p).read()
        for k, v in props.items():
            t = re.sub(rf'^{k} = .*$', f"{k} = {v}", t, flags=re.M)
        open(p, "w").write(t)

if __name__ == "__main__":
    apply(json.load(open(sys.argv[1])))
    print("applied", sys.argv[1])
