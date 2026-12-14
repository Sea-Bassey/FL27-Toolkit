import sys, zlib, struct, collections
sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, r"C:\Games\FL27_staging\admin_tools_20261120\tools"); import pesdb
N=r"C:\Games\FL27_staging\rebuild_20261121"; W=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk\_FL26Megapack\common\etc\pesdb"
_,d=pesdb.load_raw(N+r"\Player_override_values_cards.bin"); P={struct.unpack_from('<I',d,i*312+8)[0] for i in range(len(d)//312)}
_,w=pesdb.load_raw(W+r"\Player.bin"); WP={struct.unpack_from('<I',w,i*312+8)[0] for i in range(len(w)//312)}
tb=zlib.decompress(open(W+r"\Team.bin",'rb').read()[16:]); T={struct.unpack_from('<I',tb,i*1532+8)[0] for i in range(len(tb)//1532)}
pa=zlib.decompress(open(N+r"\PlayerAssignment_fa.bin",'rb').read()[16:]); R=[struct.unpack_from('<IIIHBB',pa,i*16) for i in range(len(pa)//16)]
import json,os; X=set(json.load(open(N+r"\db12_new_ids.json"))["added"]) if os.path.exists(N+r"\db12_new_ids.json") else set()
print("override players",len(P),"world players",len(WP),"27.1.2 additions",len(X),"same id set",P==WP|X)
print("assign recs",len(R),"missing players",sum(r[1] not in P for r in R),"missing teams",len({r[2] for r in R}-T),"dup entry ids",len(R)-len({r[0] for r in R}))
c=collections.Counter(r[2] for r in R); print("squads >40",[t for t,n in c.items() if n>40])
dup=collections.Counter((r[2],(r[3]&0x3ff)) for r in R); print("dup shirt numbers in a club",sum(1 for v in dup.values() if v>1))
