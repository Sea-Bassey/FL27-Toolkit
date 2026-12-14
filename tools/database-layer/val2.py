import sys, zlib, struct, collections, math, hashlib, csv
sys.stdout.reconfigure(encoding='utf-8-sig')
exec(open(r"C:\Games\FL27_staging\rebuild_20261121\scripts\fa1.py",encoding='utf-8-sig').read().split("raw=open(OUT")[0])  # PL (ovr,pos,age), pesdb, helpers
LC=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk"; W=LC+r"\_FL26Megapack\common\etc\pesdb"; OUT=r"C:\Games\FL27_staging\rebuild_20261121"
base_ids=set()
hb,db=pesdb.load_raw(LC+r"\FL27_Database\common\etc\pesdb\Player.bin")
base_ids={struct.unpack_from('<I',db,i*312+8)[0] for i in range(len(db)//312)}
pa=zlib.decompress(open(OUT+r"\PlayerAssignment_fa.bin",'rb').read()[16:])
club={}
for i in range(len(pa)//16):
    e,p,t,u,f1,f2=struct.unpack_from('<IIIHBB',pa,i*16)
    if not isnat(t): club[p]=t
ce=zlib.decompress(open(W+r"\CompetitionEntry.bin",'rb').read()[16:])
LG={9:.25,11:.13,10:.21,39:.23,12:.20,14:.25,13:.16,111:.25,119:.22,137:.17,21:.15,22:.06,139:.16,66:.10}
tl={}
for i in range(len(ce)//12):
    t=struct.unpack_from('<I',ce,i*12)[0]; c=ce[i*12+8]
    if c in LG: tl[t]=max(tl.get(t,-1),LG[c])
RR=[71,73.5,75.5,77.5,79.5,81.5,83.5,85.5]; AA=[17.5,20.5,23,26,29,32,35.5]
T=[[3.1,2.4,1.9,1.3,1,0.8,0.3],[12.5,8,4.5,3,2.3,1.2,0.6],[20,12,10,6,4,2.5,1.5],[30,28,20,15,9,4,2],[30,46,30,25,18,8,5],[60,57.5,40,35,25,15,7],[65,70,75,55,40,20,10],[80,100,120,110,70,40,20]]
F=[[70,2,1.5,1],[73,8,6,3.5],[75,18,12,8],[76,25,12,8],[77,30,22,15],[79,40,35,22],[81,55,50,30],[83,70,65,50],[85,90,80,70]]
POSF={'GK':.55,'CB':.7,'LB':.725,'RB':.725,'DMF':.9,'CMF':1,'LMF':.85,'RMF':.85,'AMF':.95,'LWF':1.05,'RWF':1.05,'SS':.85,'CF':1.1}
def seg(xs,x):
    if x<=xs[0]: return 0,0,0
    n=len(xs)-1
    if x>=xs[n]: return n,n,0
    i=0
    while x>xs[i+1]: i+=1
    return i,i+1,(x-xs[i])/(xs[i+1]-xs[i])
def table(r,a):
    ex=1; rr=r
    if r>RR[-1]: ex=1.12**(r-RR[-1]); rr=RR[-1]
    if r<RR[0]: ex=0.75**(RR[0]-r); rr=RR[0]
    i0,i1,u=seg(RR,rr); j0,j1,v=seg(AA,a); L=lambda i,j:math.log(T[i][j])
    return math.exp((L(i0,j0)*(1-v)+L(i0,j1)*v)*(1-u)+(L(i1,j0)*(1-v)+L(i1,j1)*v)*u)*ex
def floor_(r,a):
    if a>24: return 0
    c=1 if a<=19 else 2 if a<=21 else 3; f=0
    for row in F:
        if r>=row[0]: f=row[c]
    return f
h,d=pesdb.load_raw(r"C:\Games\FL27_staging\rebuild_20261121\Player_override.bin"); d=bytearray(d)
out=[]; n=0
for i in range(len(d)//312):
    pid=struct.unpack_from('<I',d,i*312+8)[0]
    if pid in base_ids: continue
    x=PL[pid]; t=club.get(pid)
    lg=-0.1 if t is None else tl.get(t,0)
    v=table(x['ovr'],x['age'])*POSF[x['pos']]*(1+lg); v=max(v,floor_(x['ovr'],x['age']))
    if v>140: v=140*(v/140)**0.8
    v=min(400,max(0.025,v))
    units=int(round(v*1e6/100)); oldv=(d[i*312+20]|d[i*312+21]<<8|d[i*312+22]<<16)*100
    d[i*312+20]=units&0xff; d[i*312+21]=(units>>8)&0xff; d[i*312+22]=(units>>16)&0xff; n+=1
    out.append((pid,x['name'],x['ovr'],x['age'],x['pos'],oldv/1e6,round(units*100/1e6,3)))
c=zlib.compress(bytes(d),9); hh=bytearray(h); struct.pack_into('<II',hh,8,len(c),len(d)); blob=bytes(hh)+c
assert zlib.decompress(blob[16:])==bytes(d)
open(OUT+r"\Player_override_values.bin",'wb').write(blob)
with open(OUT+r"\new_player_values.csv",'w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f); w.writerow(['pid','name','ovr','age','pos','old_M','new_M']); w.writerows(out)
import statistics as st
print("revalued",n,"median new",st.median(o[6] for o in out),"median old",st.median(o[5] for o in out),"md5",hashlib.md5(blob).hexdigest())
for o in sorted(out,key=lambda o:-o[6])[:8]: print(o)
ex=[o for o in out if o[2]==75 and o[3] in (20,31)][:6]; print(ex)

