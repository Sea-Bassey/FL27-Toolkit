# db12 (Admin chat 2026-11-24): merge FL27 27.1.2's database changes into our layer.
# Runs after fa4 and before order_fix. Edits Player_override.bin and PlayerAssignment_fa.bin in the staging folder.
# Rules: new players are added (ids already used by the world are skipped); club changes, signings and releases are applied
# only where our squad still matched 27.1.1; rating and name changes only where we had not edited the player.
import sys, zlib, struct, glob, os, collections, json, hashlib
sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, r"C:\Games\FL27_staging\admin_tools_20261120\tools")
import pesdb
R=312; N=r"C:\Games\FL27_staging\rebuild_20261121"; RW=r"C:\Games\FL27_staging\db12_20261123\raw"
B=os.path.expanduser(r"~\Documents\FL26 tools\FL27_baseline_2026-11-09\common\etc\pesdb"); W=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk\_FL26Megapack\common\etc\pesdb"
def ld(p): r=open(p,'rb').read(); return r[:16],zlib.decompress(r[16:])
def blob(n): return ld(glob.glob(os.path.join(RW,"blob_%03d_*.bin"%n))[0])[1]
def save(p,h,data):
    c=zlib.compress(bytes(data),9); hh=bytearray(h); struct.pack_into('<II',hh,8,len(c),len(data)); b=bytes(hh)+c
    assert zlib.decompress(b[16:])==bytes(data); open(p,'wb').write(b); return hashlib.md5(b).hexdigest()[:8]
def isnat(t): return t<100 or 1001<=t<=1199 or t in (1550,1551,5439,5440) or 5750<=t<=6061
nP,nA=blob(8),blob(9); oP,oA=ld(B+r"\Player.bin")[1],ld(B+r"\PlayerAssignment.bin")[1]
hP,P=ld(N+r"\Player_override.bin"); P=bytearray(P); hA,A=ld(N+r"\PlayerAssignment_fa.bin")
tb=ld(W+r"\Team.bin")[1]; T={struct.unpack_from('<I',tb,i*1532+8)[0] for i in range(len(tb)//1532)}
idx=lambda d:{struct.unpack_from('<I',d,i*R+8)[0]:i for i in range(len(d)//R)}
ni,oi,wi=idx(nP),idx(oP),idx(P)
rec=lambda d,i:bytes(d[i*R:(i+1)*R])
# 1. new players
new=[k for k in ni if k not in oi]; skipped=[k for k in new if k in wi]; add=[k for k in new if k not in wi]
# 2. ratings and names for players we had not edited
AB=list(pesdb.ABILITY_BITS.values()); rated=named=0
for k in ni:
    if k in oi and k in wi:
        a,b,c=rec(nP,ni[k]),rec(oP,oi[k]),rec(P,wi[k])
        if a==b: continue
        va,vb,vc=(int.from_bytes(x,'little') for x in (a,b,c))
        fa=[(va>>s)&63 for s in AB]; fb=[(vb>>s)&63 for s in AB]; fc=[(vc>>s)&63 for s in AB]
        if fa!=fb and fc==fb:
            for s,v in zip(AB,fa): pesdb.set_bits(P,wi[k],s,6,v)
            rated+=1
        if a[70:]!=b[70:] and c[70:]==b[70:]:
            P[wi[k]*R+70:(wi[k]+1)*R]=a[70:]; named+=1
recs=[rec(P,i) for i in range(len(P)//R)]+[rec(nP,ni[k]) for k in add]
recs.sort(key=lambda r:struct.unpack_from('<I',r,8)[0]); P2=b''.join(recs)
ids=[struct.unpack_from('<I',r,8)[0] for r in recs]; assert len(ids)==len(set(ids))
# 3. squads
rows=[list(struct.unpack_from('<IIIHBB',A,i*16)) for i in range(len(A)//16)]
def clubs(d):
    m=collections.defaultdict(dict)
    for i in range(len(d)//16):
        e,p,t,u,x,y=struct.unpack_from('<IIIHBB',d,i*16)
        if not isnat(t): m[p][t]=(u&0x3ff)+1
    return m
nc,oc=clubs(nA),clubs(oA)
ours=collections.defaultdict(dict); size=collections.Counter(); nums=collections.defaultdict(set); mx=collections.Counter()
for r in rows:
    size[r[2]]+=1; nums[r[2]].add((r[3]&0x3ff)+1); mx[r[2]]=max(mx[r[2]],r[3]>>10)
    if not isnat(r[2]): ours[r[1]][r[2]]=r
nextid=max(r[0] for r in rows)+1; st=collections.Counter(); present=set(ids)
def join(p,t,want):
    global nextid
    if t not in T: st['club not in world']+=1; return
    if size[t]>=40: st['club full (40), left out']+=1; return
    n=want if want and want not in nums[t] else next(x for x in range(1,100) if x not in nums[t])
    mx[t]+=1; r=[nextid,p,t,(n-1)|(min(mx[t],63)<<10),0,0]; nextid+=1; rows.append(r); ours[p][t]=r; size[t]+=1; nums[t].add(n); st['joined a club']+=1
def leave(p,t):
    r=ours[p].pop(t); rows.remove(r); size[t]-=1; nums[t].discard((r[3]&0x3ff)+1); st['left a club']+=1
for k in add:
    for t,n in nc.get(k,{}).items(): join(k,t,n)
for k in ni:
    if k not in oi or k not in present: continue
    cn,co,cu=set(nc.get(k,{})),set(oc.get(k,{})),set(ours.get(k,{}))
    if cn==co: continue
    if cu!=co: st['kept ours (we had already moved him)']+=1; continue
    if not cn and any(size[t]-1<20 for t in co): st['release skipped (squad would drop under 20)']+=1; continue
    for t in co-cn: leave(k,t)
    for t in cn-co: join(k,t,nc[k][t])
rows.sort(key=lambda r:r[0]); A2=b''.join(struct.pack('<IIIHBB',*r) for r in rows)
assert len(rows)==len({r[0] for r in rows}) and all(r[1] in present for r in rows)
json.dump({'added':add,'skipped_id_in_use':skipped},open(N+r"\db12_new_ids.json",'w'))
print("db12: new players added",len(add),"skipped (id used by the world)",len(skipped),"ratings updated",rated,"names updated",named)
print("db12 squads:",dict(st),"smallest club",min((n,t) for t,n in size.items() if not isnat(t)),"largest",max(size.values()))
print("db12 md5 Player",save(N+r"\Player_override.bin",hP,P2),"players",len(ids),"PlayerAssignment",save(N+r"\PlayerAssignment_fa.bin",hA,A2),"rows",len(rows))
