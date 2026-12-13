import csv, statistics as s
from collections import Counter
from pathlib import Path
def read(name):
    with Path(__file__).with_name(name).open() as f:
        return list(csv.DictReader(f))
r,b=read('run_runs.csv'),read('run_battles.csv')
assert len(r)==100 and len(b)==sum(int(i['duels']) for i in r)
assert all(int(x[k])==0 for x in b for k in ['timeout','stuck','invalid_actions','invariant_failures'])
scores=[]
for skill in ('beginner','expert'):
    rows=[i for i in r if i['skill']==skill]
    wins={}
    for i in rows:
        fights=[x for x in b if x['skill']==skill and x['seed']==i['seed']]
        assert len(fights)==int(i['duels'])
        assert all(x['won']=='1' for x in fights[:-1])
        assert i['result']=='victory' or int(fights[-1]['hp_end'])<=0
        wins[i['seed']]=sum(int(x['won']) for x in fights)
    assert len(wins)==50
    scores.append(wins)
    v=list(wins.values())
    print(skill,len([x for x in b if x['skill']==skill]),s.mean(v),s.median(v),min(v),max(v),sorted(Counter(v).items()))
    for k in ['result','chapter_reached','defeat_by','death_cause']:
        print(k,Counter(i[k] for i in rows))
a,e=scores
print('expert farther/tied/shorter',Counter((e[k]>a[k])-(e[k]<a[k]) for k in a))
