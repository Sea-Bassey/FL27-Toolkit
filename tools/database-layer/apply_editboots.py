import sys, struct, zlib, glob, hashlib, os, csv
sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, r"C:\Games\FL27_staging\admin_tools_20261120\tools")
import pescrypt as pc, pesdb
KEY=open(r"C:\Games\SP Football Life 2027\FL27 Admin Tools\reapply-after-build\FL_key.bin",'rb').read()
S=os.path.expanduser(r"~\Documents\SPGAME\Football Life\2027"); LC=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk"
_,d=pesdb.load_raw(LC+r"\FL27_Database\common\etc\pesdb\Player.bin")
NM={struct.unpack_from('<I',d,i*312+8)[0]:pesdb.player_name(d,i) for i in range(len(d)//312)}
ed=pc.decrypt(open(S+r"\save_no-world\EDIT00000000",'rb').read(),KEY)['data']; n=struct.unpack_from('<H',ed,96)[0]
BO={};GL={}
for k in range(n):
    b=124+k*312; pid=struct.unpack_from('<I',ed,b)[0]; u=struct.unpack_from('<I',ed,b+244)[0]
    if (u>>4)&0x3fff: BO[pid]=(u>>4)&0x3fff
    if (u>>18)&0x3fff: GL[pid]=(u>>18)&0x3fff
# boots asked for by name after the port (player id: boot id); they win over the old Edit-mode boots
MANUAL={129369:8257,  # Michael Olise: Hypervenom Phantom DF Just Do It (white, high collar), 2026-11-22
        174145:9128}  # Rio Ngumoha: F50 Elite LL Dayspark (white, gold stripes), 2026-11-23
BO.update(MANUAL)
def load(p):
    r=open(p,'rb').read(); dd=zlib.decompress(r[16:]); return r[:16],{struct.unpack_from('<I',dd,i*8)[0]:struct.unpack_from('<I',dd,i*8+4)[0] for i in range(len(dd)//8)}
def save(h,m,p):
    data=b''.join(struct.pack('<II',k,m[k]) for k in sorted(m)); c=zlib.compress(data,9); hh=bytearray(h); struct.pack_into('<II',hh,8,len(c),len(data)); blob=bytes(hh)+c
    assert zlib.decompress(blob[16:])==data; open(p,'wb').write(blob); return hashlib.md5(blob).hexdigest()[:8]
rows=[]
files=[LC+r"\FL27_Boots\common\character0\model\character\boots\BootsList.bin"]+sorted(glob.glob(LC+r"\FL27_Boots\boot-rotation\BootsList_*.bin"))
for p in files:
    h,m=load(p); ch=0
    for pid,bt in BO.items():
        if m.get(pid)!=bt:
            if p==files[0]: rows.append((pid,NM.get(pid,''),m.get(pid),bt))
            m[pid]=bt; ch+=1
    print(os.path.basename(p),"changed",ch,save(h,m,p))
# gloves: GigaPack's list under ours, our list wins, then Edit-mode gloves; goes in the override folder above the world
hg,g=load(LC+r"\_FL26Megapack\common\character0\model\character\glove\GloveList.bin"); _,o=load(LC+r"\FL27_Boots\common\character0\model\character\glove\GloveList.bin")
lost=sum(1 for k,v in o.items() if g.get(k)!=v); g.update(o); g.update(GL)
od=LC+r"\FL27_GigaPack_Overrides\common\character0\model\character\glove"; os.makedirs(od,exist_ok=True)
print("gloves: ours that GigaPack was hiding",lost,"edit gloves",GL,"total",len(g),save(hg,g,od+r"\GloveList.bin"))
with open(r"C:\Games\FL27_staging\rebuild_20261121\edit_boots_restored.csv",'w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f); w.writerow(['pid','name','boot_before','boot_from_edit']); w.writerows(rows)
print("players whose boots changed",len(rows)); print([(r[1],r[2],r[3]) for r in rows if 'Madjo' in r[1] or 'Dijk' in r[1]])
