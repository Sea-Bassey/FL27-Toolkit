# independent re-decode of the built batch (does not import the builder)
import os
import sys,struct,zlib,hashlib
sys.path.insert(0,r"C:\Games\FL27_staging\admin_tools_20261120\tools")
import pescrypt
T=r"C:\Games\FL27_staging\tactics_20261123"; OUT=T+r"\batch1"
LIVE=os.path.expanduser(r"~\Documents\SPGAME\Football Life\2027\save\EDIT00000000")
W=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk\_FL26Megapack\common\etc\pesdb"
KEY=open(r"C:\Games\SP Football Life 2027\FL27 Admin Tools\reapply-after-build\FL_key.bin",'rb').read()
P=['GK','CB','LB','RB','DMF','CMF','LMF','RMF','AMF','LWF','RWF','SS','CF']
BOX={'GK':(3,3,52,52),'CB':(7,15,14,92),'LB':(7,15,5,20),'RB':(7,15,84,99),'DMF':(16,25,27,80),'CMF':(16,34,18,91),'LMF':(16,34,5,20),'RMF':(16,34,84,99),'AMF':(26,34,21,83),'LWF':(35,47,5,20),'RWF':(35,47,84,99),'SS':(35,47,8,97),'CF':(40,47,22,82)}
def fail(m): print("VERIFY FAILED:",m); sys.exit(1)
a=pescrypt.decrypt(open(LIVE,'rb').read(),KEY)['data']; b=pescrypt.decrypt(open(OUT+r"\EDIT00000000",'rb').read(),KEY)['data']
if len(a)!=len(b): fail("size")
TB,TS=0xA09880,0x274; RB,RS=0x9D4648,0x11C; nt,=struct.unpack_from('<H',b,100)
if a[:TB]!=b[:TB] or a[TB+nt*TS:]!=b[TB+nt*TS:]: fail("bytes outside the tactics table changed")
ch=[t for t in range(nt) if a[TB+t*TS:TB+(t+1)*TS]!=b[TB+t*TS:TB+(t+1)*TS]]
print("teams changed in the Edit file:",len(ch))
BUILT=[int(x) for x in open(OUT+r"\count.txt").read().split(",")]
if any(struct.unpack_from("<I",b,TB+t*TS)[0] not in BUILT for t in ch): fail("a team outside the build changed")
def forms(blk,p):
    o=4+160*p; return [[(P[blk[o+33*f+k]],blk[o+33*f+11+2*k],blk[o+33*f+12+2*k]) for k in range(11)] for f in range(3)]
tac=zlib.decompress(open(OUT+r"\Tactics.bin",'rb').read()[16:]); tf=zlib.decompress(open(OUT+r"\TacticsFormation.bin",'rb').read()[16:])
wt=zlib.decompress(open(W+r"\Tactics.bin",'rb').read()[16:]); wf=zlib.decompress(open(W+r"\TacticsFormation.bin",'rb').read()[16:])
if len(tac)!=len(wt) or len(tf)!=len(wf): fail("db size")
DB={}
for i in range(len(tac)//12):
    tid,team,v=struct.unpack_from('<III',tac,i*12); DB[tid]=(team,(v>>24)&1,v)
FM={}
for i in range(len(tf)//12):
    tid,pos,y,x,fs=struct.unpack_from('<IB3xBBBx',tf,i*12); FM[(tid,fs>>4,fs&15)]=(P[pos],y,x)
ids=BUILT; ch=[t for t in range(nt) if struct.unpack_from('<I',b,TB+t*TS)[0] in BUILT]; print('built teams checked:',len(ch))
# db: records of other teams untouched
for i in range(len(tac)//12):
    if struct.unpack_from('<I',tac,i*12+4)[0] not in ids and tac[i*12:i*12+12]!=wt[i*12:i*12+12]: fail("db tactics other team")
oth=sum(1 for i in range(len(tf)//12) if tf[i*12:i*12+12]!=wf[i*12:i*12+12] and DB[struct.unpack_from('<I',tf,i*12)[0]][0] not in ids)
if oth: fail("db formation other team")
n=0
for t in ch:
    blk=b[TB+t*TS:TB+(t+1)*TS]; team=struct.unpack_from('<I',blk,0)[0]
    squad=len([x for x in struct.unpack_from('<40I',b,RB+t*RS+4) if x])
    lu=list(blk[484:524])
    if sorted(lu)!=sorted(a[TB+t*TS+484:TB+t*TS+524]) or len(set(lu[:11]))!=11 or max(lu[:11])>=squad: fail("lineup %d"%team)
    if any(j>=squad for j in blk[530:533]) or len(set(blk[530:533]))!=3 or any(j not in lu[:11] for j in blk[530:533]): fail("join attack %d"%team)
    if blk[537]!=1: fail("switch %d"%team)
    for p in range(3):
        o=4+160*p
        if blk[o+156]!=1: fail("fluid %d"%team)
        sr,na,dl,cp,nd=blk[o+140:o+145]
        if not(1<=sr<=10 and 1<=na<=3 and 1<=dl<=10 and 1<=cp<=10 and 1<=nd<=3): fail("sliders %d"%team)
        for f,s in enumerate(forms(blk,p)):
            if s[0]!=('GK',3,52): fail("gk %d"%team)
            for pos,y,x in s:
                y0,y1,x0,x1=BOX[pos]
                if not(y0<=y<=y1 and x0<=x<=x1): fail("zone %d p%d f%d %s %d %d"%(team,p,f,pos,x,y))
            if len({(y,x) for _,y,x in s})!=11: fail("overlap %d"%team)
            cb=[y for q,y,x in s if q=='CB']; fb=[y for q,y,x in s if q in('LB','RB')]
            if cb and fb and min(fb)<max(cb): fail("full-back below centre-back %d p%d f%d"%(team,p,f))
            n+=1
    # presets 1 and 2 equal the database records
    for tid,(tm,p,v) in DB.items():
        if tm==team:
            o=4+160*p
            for f,s in enumerate(forms(blk,p)):
                for k in range(11):
                    if FM[(tid,f,k)]!=s[k]: fail("db formation mismatch %d"%team)
            st=list(blk[o+99:o+106]); bits=[(v>>x)&1 for x in (25,30,28,23,29,27,26)]
            if st!=bits or (v&15)+1!=blk[o+143] or ((v>>4)&15)+1!=blk[o+140] or ((v>>8)&15)+1!=blk[o+142]: fail("db styles mismatch %d"%team)
print("phases checked",n,"(changed clubs x 3 presets x 3): zones, no overlaps, full-backs not below centre-backs, line-ups, join attack, database = Edit presets 1 and 2")
# database check for every built club, including those not in the Edit file
bad=0; nb=0
for tid,(tm,p,v) in DB.items():
    if tm in BUILT:
        nb+=1
        for f in range(3):
            s=[FM[(tid,f,k)] for k in range(11)]
            if s[0]!=('GK',3,52): fail("db gk %d"%tm)
            for pos,y,x in s:
                y0,y1,x0,x1=BOX[pos]
                if not(y0<=y<=y1 and x0<=x<=x1): fail("db zone %d %s"%(tm,pos))
            if len({(y,x) for _,y,x in s})!=11: fail("db overlap %d"%tm)
            cb=[y for q,y,x in s if q=='CB']; fb=[y for q,y,x in s if q in('LB','RB')]
            if cb and fb and min(fb)<max(cb): fail("db full-back below centre-back %d"%tm)
        if (v&15)+1<1 or ((v>>8)&15)+1>10: fail("db sliders %d"%tm)
print("database presets checked for all built clubs:",nb)
print("VERIFY OK")
