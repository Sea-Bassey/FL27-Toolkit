# order_fix (Admin chat 2026-11-23): squad ORDER decides who starts (first 11 fill the world's formation slots).
# Our restored squads were in the old Edit-data order (keepers first), so e.g. Szczesny landed on a CB slot.
# For every club that exists in the world: world order first for players both have; a world starter we do not have
# is replaced by our best unused player of the same position (then same group); the rest follow, best first.
import sys, zlib, struct, collections, hashlib
sys.stdout.reconfigure(encoding='utf-8')
exec(open(r"C:\Games\FL27_staging\rebuild_20261121\scripts\fa1.py",encoding='utf-8-sig').read().split("# sanity")[0])
N=r"C:\Games\FL27_staging\rebuild_20261121"
GRP={'GK':'GK','CB':'CB','LB':'FB','RB':'FB','DMF':'MID','CMF':'MID','AMF':'MID','LMF':'WIDE','RMF':'WIDE','LWF':'ATT','RWF':'ATT','SS':'ATT','CF':'ATT'}
def load(p):
    raw=open(p,'rb').read(); d=zlib.decompress(raw[16:]); return raw[:16],[list(struct.unpack_from('<IIIHBB',d,i*16)) for i in range(len(d)//16)]
hp,recs=load(N+r"\PlayerAssignment_fa.bin"); _,wrecs=load(W+r"\PlayerAssignment.bin")
world=collections.defaultdict(list)
for r in sorted(wrecs,key=lambda r:r[3]>>10): world[r[2]].append(r[1])
ours=collections.defaultdict(list)
for r in recs: ours[r[2]].append(r)
changed=0; subs=0
for t,rs in ours.items():
    if isnat(t) or t not in world: continue
    mine={r[1]:r for r in rs}; used=[]; pool=set(mine)
    def best(pos,exact):
        c=[p for p in pool if p in PL and ((PL[p]['pos']==pos) if exact else (GRP[PL[p]['pos']]==GRP[pos]))]
        return max(c,key=lambda p:PL[p]['ovr']) if c else None
    w=world[t]
    for k,p in enumerate(w):
        if p in pool: used.append(p); pool.discard(p)
        elif k<11 and p in PL:
            wstart=set(w[:11]); cand=None
            for exact in (True,False):
                c=[q for q in pool if q not in wstart and q in PL and ((PL[q]['pos']==PL[p]['pos']) if exact else (GRP[PL[q]['pos']]==GRP[PL[p]['pos']]))]
                if c: cand=max(c,key=lambda q:PL[q]['ovr']); break
            if cand: used.append(cand); pool.discard(cand); subs+=1
    used+=sorted(pool,key=lambda p:-(PL[p]['ovr'] if p in PL else 0))
    for k,p in enumerate(used):
        r=mine[p]; new=(r[3]&0x3ff)|(k<<10)
        if new!=r[3]: r[3]=new; changed+=1
for t,rs in ours.items():
    o=sorted(r[3]>>10 for r in rs); assert o==list(range(len(rs))) or isnat(t) or t not in world,(t,o[:5])
recs.sort(key=lambda r:r[0])
data=b''.join(struct.pack('<IIIHBB',*r) for r in recs); c=zlib.compress(data,9); hh=bytearray(hp); struct.pack_into('<II',hh,8,len(c),len(data)); blob=bytes(hh)+c
assert zlib.decompress(blob[16:])==data; open(N+r"\PlayerAssignment_fa.bin",'wb').write(blob)
print("order_fix: entries re-ordered",changed,"starter slots filled by a stand-in",subs,"md5",hashlib.md5(blob).hexdigest())
b=sorted(ours[108],key=lambda r:r[3]>>10)[:11]; print("Barcelona first 11:",[PL[r[1]]['pos']+' '+PL[r[1]]['name'] for r in b])
