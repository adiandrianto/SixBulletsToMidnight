import csv,collections
def runs(path):
 return {int(i['seed']):i for i in csv.DictReader(open(path)) if i['skill']=='expert'}
a=runs('run_runs.csv')
v=[list(map(int,l.split(',')[1:])) for l in open('visits.txt',encoding='utf16') if l.startswith('VISIT,')]
print(len(v),v[-1],collections.Counter(i[2] for i in v),sum(i[3] for i in v),sum(i[6] for i in v),sum(i[7] for i in v))
b=runs('inventory/run_runs.csv')
print('matched',sum(a[k]==b[k] for k in b),len(b))
last={i[0]:i for i in v}
d=[last[k] for k in b if b[k]['result']=='defeat']
print(len(d),collections.Counter(i[4] for i in d),sum(i[5] for i in d),sum(i[6] for i in d),sum(i[2] for i in v),sum(i[6]>0 for i in last.values()))
if len(b)==50:
 assert all(last[k][1]==int(b[k]['duels']) and last[k][5]==int(b[k]['pouch_end']) for k in b)
 with open('inventory/visits.csv','w',newline='') as f:
  w=csv.writer(f);w.writerow('seed duel bought packed_gain packed owned worn newly_equipped'.split());w.writerows(v)
print([[(x,a[k][x],b[k][x]) for x in a[k] if a[k][x]!=b[k][x]] for k in b if a[k]!=b[k]][:3])
