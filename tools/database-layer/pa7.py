import os
import sys
sys.stdout.reconfigure(encoding='utf-8')
import sys, zlib, struct, collections, hashlib, json
sys.path.insert(0, r"C:\Games\FL27_staging\admin_tools_20261120\tools")
import pescrypt as pc
KEY=open(r"C:\Games\SP Football Life 2027\FL27 Admin Tools\reapply-after-build\FL_key.bin",'rb').read()
S=os.path.expanduser(r"~\Documents\SPGAME\Football Life\2027")
old=pc.decrypt(open(S+r"\save_no-world\EDIT00000000",'rb').read(),KEY)['data']
def isnat(t): return t<100 or 1001<=t<=1199 or t in (1550,1551,5439,5440) or 5750<=t<=6061
OR={}
for t in range(745):
    o=0x9D4648+t*0x11C; tid=struct.unpack_from('<I',old,o)[0]
    pids=struct.unpack_from('<40I',old,o+4); nums=struct.unpack_from('<40H',old,o+164)
    OR[tid]=[(p,i,nums[i]) for i,p in enumerate(pids) if p]
src=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk\_FL26Megapack\common\etc\pesdb\PlayerAssignment.bin"
raw=open(src,'rb').read(); h=raw[:16]; d=zlib.decompress(raw[16:])
recs=[list(struct.unpack_from('<IIIHBB',d,i*16)) for i in range(len(d)//16)]
assert len(set(r[0] for r in recs))==len(recs)
world_teams=set(r[2] for r in recs)
port=[t for t in OR if not isnat(t) and t in world_teams]
print("base clubs to restore",len(port))
keep={(r[2],r[1]):r for r in recs}
portset=set(port)
new=[r for r in recs if r[2] not in portset]
nid=max(r[0] for r in recs)+1; reused=added=0
for t in port:
    for p,i,n in OR[t]:
        old_r=keep.get((t,p))
        if old_r: e,f1=old_r[0],old_r[4]; reused+=1
        else: e,f1=nid,0; nid+=1; added+=1
        new.append([e,p,t,((n-1)&0x3ff)|(i<<10),f1,0])
# conflicts: player in a restored base club AND a GigaPack club. If stock FL27 had him without a club,
# our old free-agent placement put him in the base club: GigaPack's real club wins. Otherwise ours wins.
br=open(os.path.expanduser(r"~\Documents\FL26 tools\FL27_baseline_2026-11-09\common\etc\pesdb\PlayerAssignment.bin"),'rb').read(); bd=zlib.decompress(br[16:])
stock_club=set(struct.unpack_from('<I',bd,i*16+4)[0] for i in range(len(bd)//16) if not isnat(struct.unpack_from('<I',bd,i*16+8)[0]))
giga_club=collections.defaultdict(set)
for r in recs:
    if r[2] not in portset and not isnat(r[2]): giga_club[r[1]].add(r[2])
back=set()
for t in port:
    for p,i,n in OR[t]:
        if p in giga_club and p not in stock_club: back.add((t,p))
print('players returned to their GigaPack club (were our free-agent placements):',len(back))
new=[r for r in new if (r[2],r[1]) not in back]
# reorder restored squads that lost players
for t in port:
    rs=[r for r in new if r[2]==t]
    for k,r in enumerate(sorted(rs,key=lambda r:r[3]>>10)): r[3]=(r[3]&0x3ff)|(k<<10)
# conflicts: player in a restored base club AND another club (not national)
inport=collections.defaultdict(list)
for r in new:
    if r[2] in portset: inport[r[1]].append(r[2])
dups=[p for p,ts in inport.items() if len(ts)>1]
removed=collections.Counter(); out=[]
for r in new:
    if r[2] not in portset and not isnat(r[2]) and r[1] in inport:
        removed[r[2]]+=1; continue
    out.append(r)
# squad sizes for clubs that lost players
size=collections.Counter(r[2] for r in out)
low=[(t,size[t],removed[t]) for t in removed if size[t]<18]
print("reused",reused,"added",added,"dup players across restored clubs",len(dups))
print("players removed from other clubs",sum(removed.values()),"clubs touched",len(removed),"clubs now under 18",len(low), low[:15])
# GigaPack's base-club players now without any club
before_club=collections.defaultdict(set)
for r in recs:
    if not isnat(r[2]): before_club[r[1]].add(r[2])
after_club=set(r[1] for r in out if not isnat(r[2]))
freed=[p for p in before_club if p not in after_club]
print("players left without a club by the restore",len(freed))
over=[t for t,c in size.items() if c>40]; print("clubs over 40",over[:10])
out.sort(key=lambda r:r[0])
data=b''.join(struct.pack('<IIIHBB',*r) for r in out)
c=zlib.compress(data,9); hh=bytearray(h); struct.pack_into('<II',hh,8,len(c),len(data)); blob=bytes(hh)+c
assert zlib.decompress(blob[16:])==data
open(r"C:\Games\FL27_staging\rebuild_20261121\PlayerAssignment.bin",'wb').write(blob)
json.dump({'freed':freed,'removed':dict(removed),'low':low},open(r"C:\Games\FL27_staging\rebuild_20261121\rosters_log.json",'w'))
print("records",len(out),"md5",hashlib.md5(blob).hexdigest())

