import csv, sys, os, collections
out = sys.argv[1]
CH = ["chapter_01","chapter_02","chapter_03","chapter_04","chapter_05","chapter_06"]
for name in ["beginner","expert"]:
    p = os.path.join(out, name, "run_runs.csv")
    if not os.path.exists(p): print(name, "missing"); continue
    rows = list(csv.DictReader(open(p)))
    n = len(rows)
    clears = []
    for i, ch in enumerate(CH):
        c = sum(1 for r in rows if r["result"]=="victory" or (r["chapter_reached"] in CH and CH.index(r["chapter_reached"])>i))
        clears.append(c)
    print(f"== {name} ({n} runs)  clear%: " + "  ".join(f"C{i+1} {100*c/n:.0f}%" for i,c in enumerate(clears)))
    killers = collections.Counter(r["defeat_by"] for r in rows if r["result"]!="victory")
    print("   killed by:", ", ".join(f"{k}:{v}" for k,v in killers.most_common(12)))
    b = list(csv.DictReader(open(os.path.join(out,name,"run_battles.csv"))))
    agg = collections.OrderedDict()
    for r in b:
        e = r["encounter"]; a = agg.setdefault(e,[0,0,0.0,0.0])
        a[0]+=1; a[1]+=int(r["won"]); a[2]+=float(r["turns"]); a[3]+=float(r["damage_received"])
    line=[]
    for e,(t,w,tu,dr) in agg.items():
        line.append(f"{e}:{w}/{t} t{tu/t:.1f} dmg{dr/t:.0f}")
    print("   ", " | ".join(line))
