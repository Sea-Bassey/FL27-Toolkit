import sys,zlib,struct,glob,os,re,collections
sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, r"C:\Games\FL27_staging\admin_tools_20261120\tools")
import pesdb
R=r"C:\Games\FL27_staging\db12_20261123\raw"; B=os.path.expanduser(r"~\Documents\FL26 tools\FL27_baseline_2026-11-09\common\etc\pesdb")
def ld(p): r=open(p,'rb').read(); return zlib.decompress(r[16:])
def blob(n): return ld(glob.glob(os.path.join(R,"blob_%03d_*.bin"%n))[0])
nP,nA,nT=blob(8),blob(9),blob(12); oP,oA,oT=ld(B+r"\Player.bin"),ld(B+r"\PlayerAssignment.bin"),ld(B+r"\Team.bin")
print('sizes new/old P',len(nP)//312,len(oP)//312,'A',len(nA)//16,len(oA)//16,'T bytes',len(nT),len(oT))
import math
g=math.gcd(len(nT),len(oT)); print('team gcd',g,[s for s in range(200,3000) if g%s==0])
def players(d): return {struct.unpack_from('<I',d,i*312+8)[0]:i for i in range(len(d)//312)}
np_,op_=players(nP),players(oP)
new=[k for k in np_ if k not in op_]; gone=[k for k in op_ if k not in np_]
print('players new',len(new),'removed',len(gone))
chg=[k for k in np_ if k in op_ and nP[np_[k]*312:(np_[k]+1)*312]!=oP[op_[k]*312:(op_[k]+1)*312]]
print('players with any changed byte',len(chg))
# ability changes
AB=pesdb.ABILITY_BITS
def ov(d,i):
    v=int.from_bytes(d[i*312:(i+1)*312],'little'); return {k:((v>>b)&63)+40 for k,b in AB.items()}
abil=0;big=[]
for k in chg:
    a,b=ov(nP,np_[k]),ov(oP,op_[k])
    df=sum(a[x]-b[x] for x in AB)
    if a!=b:
        abil+=1; big.append((abs(df),df,pesdb.player_name(nP,np_[k]),k))
print('players with ability changes',abil); big.sort(reverse=True); print('biggest total ability swings',[(x[2],x[1]) for x in big[:15]])
namechg=[(pesdb.player_name(oP,op_[k]),pesdb.player_name(nP,np_[k])) for k in chg if pesdb.player_name(oP,op_[k])!=pesdb.player_name(nP,np_[k])]
print('name changes',len(namechg),namechg[:10])
print('sample new players',[pesdb.player_name(nP,np_[k]) for k in new[:40]])
def assign(d):
    m=collections.defaultdict(set)
    for i in range(len(d)//16):
        e,p,t,u,_,_=struct.unpack_from('<IIIHBB',d,i*16); m[p].add(t)
    return m
na,oa=assign(nA),assign(oA)
moved=[k for k in na if k in oa and na[k]!=oa[k]]
print('players whose club set changed',len(moved),'newly assigned',len([k for k in na if k not in oa]),'no longer assigned',len([k for k in oa if k not in na]))
nt=set(t for s in na.values() for t in s); ot=set(t for s in oa.values() for t in s)
print('teams with squads new/old',len(nt),len(ot),'added',sorted(nt-ot)[:40],'removed',sorted(ot-nt)[:40])
import pickle; pickle.dump({'new':new,'gone':gone,'moved':moved},open(r"C:\Games\FL27_staging\db12_20261123\diff.pkl",'wb'))
