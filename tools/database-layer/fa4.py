import sys
sys.stdout.reconfigure(encoding='utf-8')
import sys, zlib, struct, collections, random, hashlib, json, csv
sys.path.insert(0, r"C:\Games\FL27_staging\admin_tools_20261120\tools")
import pesdb
R=312; LC=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk"; W=LC+r"\_FL26Megapack\common\etc\pesdb"; OUT=r"C:\Games\FL27_staging\rebuild_20261121"
def isnat(t): return t<100 or 1001<=t<=1199 or t in (1550,1551,5439,5440) or 5750<=t<=6061
h,d=pesdb.load_raw(r"C:\Games\FL27_staging\rebuild_20261121\Player_override.bin")
ORDER=['atk','ball_ctrl','drib','tight_pos','lowpass','loftpass','finish','header','place_kick','swerve','speed','exp_pwr','kick_pwr','jump','phys_cont','body_ctrl','stamina','def','ball_win','aggres','gk','catching','clearing','reflex','cover']
OVR_W=[[0,0,6,6,7,5,7,7,14,17,17,15,31],[0,0,9,9,18,23,15,15,23,19,19,19,23],[0,0,9,9,10,16,17,17,17,15,15,13,9],[0,0,5,5,5,8,8,8,7,7,7,6,5],[0,0,0,0,18,23,7,7,21,5,5,9,0],[0,0,14,14,19,21,12,12,14,9,9,9,0],[0,0,0,0,0,0,0,0,17,11,11,14,36],[0,22,0,0,0,0,0,0,0,0,0,0,3],[0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,12,0,4,4,0,0,0,0,0],[0,10,16,16,3,4,24,24,5,15,15,9,5],[0,0,14,14,3,6,21,21,7,15,15,21,5],[0,0,0,0,0,0,0,0,0,5,5,6,3],[11,19,11,11,5,0,0,0,0,0,0,0,3],[11,19,8,8,9,3,0,0,2,2,2,2,8],[0,0,4,4,4,2,0,0,3,4,4,5,2],[0,9,14,14,14,17,13,13,3,6,6,4,0],[0,25,14,14,7,3,0,0,0,0,0,0,0],[0,17,8,8,3,0,0,0,0,0,0,0,0],[0,8,5,5,1,0,0,0,0,0,0,0,0]]
BON=[8,8,9,9,9,8,8,8,8,10,10,9,8]; WF=[0,23,56,56,23,23,56,56,37,47,47,37,38]
def curve(a):
    if a<=61: return a-9
    adj={62:-6,63:-4,64:-2,65:0,66:1,67:3,68:5,69:6,70:7,71:8}
    if a in adj: return a+adj[a]
    return a+10 if a<=73 else a+12 if a<=75 else a+13 if a<=77 else a+14
def ovr(ab,pi,wf):
    s=sum((ab[k]-25)*OVR_W[k][pi] for k in range(20)); gka=(ab[20]+ab[24])//2; gkr=(ab[21]+ab[22]+ab[23])//3
    if pi==0: s+=(gka-25)*50+(gkr-25)*48
    s+=(wf-1)*WF[pi]; base=(s+50)//100+BON[pi]
    if pi==0: return max(40,base)
    avg=((sum(ab[:20])+gka+gkr)*100//22+50)//100
    return max(40,(base*60+curve(avg)*40+50)//100)
PL={}
for i in range(len(d)//R):
    v=pesdb.rec_int(d,i); pid=struct.unpack_from('<I',d,i*R+8)[0]
    ab=[pesdb.get_bits(v,pesdb.ABILITY_BITS[k],6)+40 for k in ORDER]
    pi=pesdb.get_bits(v,434,4); pi=pi if pi<13 else 5
    PL[pid]=dict(ovr=ovr(ab,pi,pesdb.get_bits(v,462,2)+1),pos=pesdb.REG_POS[pi],age=pesdb.get_bits(v,408,6)+15,name=pesdb.player_name(d,i))
# sanity: a few stars
for n in ('Lamine Yamal','Erling Haaland','Declan Rice','Harry Kane'):
    x=[(k,p) for k,p in PL.items() if p['name']==n]; print(x[:1])
raw=open(OUT+r"\PlayerAssignment.bin",'rb').read(); hp=raw[:16]; pa=zlib.decompress(raw[16:])
recs=[list(struct.unpack_from('<IIIHBB',pa,i*16)) for i in range(len(pa)//16)]
ce=zlib.decompress(open(W+r"\CompetitionEntry.bin",'rb').read()[16:])
inc=set(struct.unpack_from('<I',ce,i*12)[0] for i in range(len(ce)//12))
tb=zlib.decompress(open(W+r"\Team.bin",'rb').read()[16:])
TN={struct.unpack_from('<I',tb,i*1532+8)[0]:tb[i*1532+368:i*1532+420].split(b'\0')[0].decode('utf8','replace') for i in range(len(tb)//1532)}
squad=collections.defaultdict(list); clubbed=set()
for r in recs:
    squad[r[2]].append(r)
    if not isnat(r[2]): clubbed.add(r[1])
clubs=[t for t in squad if not isnat(t) and t in inc]
GRP={'GK':'GK','CB':'CB','LB':'FB','RB':'FB','DMF':'MID','CMF':'MID','AMF':'MID','LMF':'WIDE','RMF':'WIDE','LWF':'ATT','RWF':'ATT','SS':'ATT','CF':'ATT'}
NORM={'GK':3,'CB':5,'FB':4,'MID':7,'WIDE':2,'ATT':5}
def stats(t):
    ps=[PL[r[1]] for r in squad[t] if r[1] in PL]; o=sorted((p['ovr'] for p in ps),reverse=True)[:16]
    return (sum(o)/len(o) if o else 0), collections.Counter(GRP[p['pos']] for p in ps)
ST={t:stats(t) for t in clubs}
fa=[p for p,x in PL.items() if p not in clubbed and x['ovr']>=76 and (x['age']<=34 or x['ovr']>=77)]
rng=random.Random(2011); rng.shuffle(fa)
take=sorted(fa[:round(len(fa)*0.9)],key=lambda p:-PL[p]['ovr'])
print("free agents 76+ eligible",len(fa),"to place",len(take))
nid=max(r[0] for r in recs)+1; added=collections.Counter(); placed=[]
def add(p,t):
    global nid
    used={(r[3]&0x3ff)+1 for r in squad[t]}; num=next(n for n in range(1,100) if n not in used)
    r=[nid,p,t,(num-1)|(len(squad[t])<<10),0,0]; nid+=1; recs.append(r); squad[t].append(r); ST[t]=stats(t)
for p in take:
    x=PL[p]; g=GRP[x['pos']]; best=None
    for t in clubs:
        if len(squad[t])>=34 or added[t]>=2: continue
        avg,cnt=ST[t]
        if not (x['ovr']-8<=avg<=x['ovr']+1): continue
        need=NORM[g]-cnt.get(g,0)
        sc=need*10-abs(x['ovr']-(avg+3))+rng.random()
        if best is None or sc>best[0]: best=(sc,t,need,avg)
    if best:
        add(p,best[1]); added[best[1]]+=1; placed.append((x['name'],x['ovr'],x['age'],x['pos'],TN.get(best[1],best[1]),round(best[3],1),best[2]))
print("placed",len(placed),"unplaced",len(take)-len(placed))
# low squads to 18
wd=zlib.decompress(open(W+r'\PlayerAssignment.bin','rb').read()[16:]); before=collections.Counter(struct.unpack_from('<I',wd,i*16+8)[0] for i in range(len(wd)//16))
lows=[t for t in clubs if len(squad[t])<18 and before[t]>len(squad[t])]
print('clubs that dropped under 18:',[(TN.get(t,t),before[t],len(squad[t])) for t in lows])
pool=sorted([p for p,x in PL.items() if p not in clubbed and p not in {q for q,*_ in []} and x['age']<=33],key=lambda p:-PL[p]['ovr'])
pool=[p for p in pool if all(p!=r[1] for r in [])]
used=set(r[1] for r in recs if not isnat(r[2])); fill=[]
for t in lows:
    avg,_=ST[t]
    import re
    young=bool(re.search(r'U ?1\d|U ?2\d|Under|\bB\b|\bII\b|Liefering|Jong|Primavera',TN.get(t,'')))
    cands=sorted([p for p in pool if p not in used and PL[p]['ovr']<=avg+2 and (not young or PL[p]['age']<=23)],key=lambda p:abs(PL[p]['ovr']-avg))
    while len(squad[t])<18 and cands:
        p=cands.pop(0); add(p,t); used.add(p); fill.append((TN.get(t,t),PL[p]['name'],PL[p]['ovr']))
print("low clubs",len(lows),"filled",len(fill), "still under 18",[TN.get(t,t) for t in lows if len(squad[t])<18])
cnt=collections.Counter(r[1] for r in recs if not isnat(r[2]))
print("players in >1 club now (should equal the 70 pre-existing):",sum(1 for c in cnt.values() if c>1))
recs.sort(key=lambda r:r[0])
data=b''.join(struct.pack('<IIIHBB',*r) for r in recs); c=zlib.compress(data,9); hh=bytearray(hp); struct.pack_into('<II',hh,8,len(c),len(data)); blob=bytes(hh)+c
assert zlib.decompress(blob[16:])==data
open(OUT+r"\PlayerAssignment_fa.bin",'wb').write(blob)
with open(OUT+r"\free_agents_placed.csv",'w',newline='',encoding='utf-8') as f:
    w=csv.writer(f); w.writerow(['player','ovr','age','pos','club','club_top16_avg','need']); w.writerows(placed)
    w.writerow([]); w.writerow(['fill club','player','ovr']); w.writerows(fill)
print("md5",hashlib.md5(blob).hexdigest())



