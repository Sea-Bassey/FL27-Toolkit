import sys, struct, zlib, collections, os, random, csv, hashlib
sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, r"C:\Games\FL27_staging\admin_tools_20261120\tools"); import pesdb, pescrypt as pc
SA=r"C:\Games\SP Football Life 2027\SiderAddons"; P=SA+r"\content\prdx"; OUT=r"C:\Games\FL27_staging\prdx_random_20261122"
raw=open(P+r"\config.txt",'rb').read(); txt=raw.decode('utf-8-sig')
have={int(l.split('=')[0]) for l in txt.splitlines() if '=' in l and l.split('=')[0].strip().isdigit()}
def ex(c,a): 
    d=os.path.join(P,'addon',c,a); return os.path.isdir(os.path.join(d,'#Win')) or os.path.isdir(os.path.join(d,'nocloth','#Win'))
def files(c,a):
    d=os.path.join(P,'addon',c,a,'#Win'); return {f[:-4] for f in os.listdir(d)} if os.path.isdir(d) else set()
G={}
socks=[]
for c in ('Socks Regular Shinpads','Socks Small Shinpads','Socks Micro Shinpads','Socks Without Shinpad'):
    socks+=[(c,a) for a in os.listdir(os.path.join(P,'addon',c))]
socks+=[('Sock-Exposed Shinpads','Solid Black_Shinpads'),('Sock-Exposed Shinpads','Solid White_Shinpads')]
G['socks']=socks
G['holes']=[('Socks Holes',a) for a in os.listdir(os.path.join(P,'addon','Socks Holes'))]
G['shorts']=[('Shorts Variations',a) for a in ('Baggy_Shorts','Drawstring_Shorts','Short_Shorts','Shorts Roll-Up_Both','Shorts Roll-Up_Left','Shorts Roll-Up_Right')]
G['hand']=[('Accessories',a) for a in ('Finger Tape_L','Finger Tape_R','Wrist Athletic Tape_L','Wrist Athletic Tape_R','Wrist Athletic with Finger Tape_L','Wrist Athletic with Finger Tape_R')]
G['wrist']=[('Accessories',a) for a in ('Wrist Rubber Bracelet','Wrist Rubber Bracelet Medium','Wrist Sweatband','Wrist Tape Long','Wrist Tape Extra Long')]
G['halfsleeve']=[('Sleeve',a) for a in ('Half Sleeve','Half Sleeve_Left','Half Sleeve_Right')]
G['rollup']=[('Roll Up Sleeve',a) for a in ('Short Sleeve_LR','Short Sleeve_Left','Short Sleeve_Right','Elbow','Forearm','Forearm_Left','Forearm_Right')]
for k in G:
    miss=[a for c,a in G[k] if not ex(c,a)]; G[k]=[(c,a) for c,a in G[k] if ex(c,a)]
    print(k,len(G[k]),"missing:",miss)
W={'socks':45,'holes':10,'shorts':15,'hand':10,'wrist':7,'halfsleeve':6,'rollup':7}
# players
pa=zlib.decompress(open(SA+r"\livecpk\FL27_GigaPack_Overrides\common\etc\pesdb\PlayerAssignment.bin",'rb').read()[16:])
def isnat(t): return t<100 or 1001<=t<=1199 or t in (1550,1551,5439,5440) or 5750<=t<=6061
club=sorted({struct.unpack_from('<I',pa,i*16+4)[0] for i in range(len(pa)//16) if not isnat(struct.unpack_from('<I',pa,i*16+8)[0])})
_,d=pesdb.load_raw(SA+r"\livecpk\FL27_GigaPack_Overrides\common\etc\pesdb\Player.bin")
GK=set(); NM={}
for i in range(len(d)//312):
    pid=struct.unpack_from('<I',d,i*312+8)[0]; NM[pid]=pesdb.player_name(d,i)
    if pesdb.get_bits(pesdb.rec_int(d,i),434,4)==0: GK.add(pid)
KEY=open(r"C:\Games\SP Football Life 2027\FL27 Admin Tools\reapply-after-build\FL_key.bin",'rb').read()
ed=pc.decrypt(open(os.path.expanduser(r"~\Documents\SPGAME\Football Life\2027\save\EDIT00000000"),'rb').read(),KEY)['data']
edited={struct.unpack_from('<I',ed,124+k*312)[0] for k in range(struct.unpack_from('<H',ed,96)[0])}
ap=r"\livecpk\FL27_Database\common\character0\model\character\appearance\PlayerAppearance.bin"
r=open(SA+ap,'rb').read(); hdr=r[:16]; a=bytearray(zlib.decompress(r[16:])); idx={struct.unpack_from('<I',a,i*60)[0]:i for i in range(len(a)//60)}
cand=[p for p in club if p not in have and p not in edited]
rng=random.Random(20261122); pick=rng.sample(cand,round(len(cand)*0.20))
print("club",len(club),"no config",len(cand),"picked",len(pick),"with record",sum(p in idx for p in pick))
rows=[]; cnt=collections.Counter(); sync=collections.Counter()
for p in sorted(pick):
    rec=p in idx; gk=p in GK
    groups=['socks','holes','shorts'] if gk else list(W)
    if not rec: groups=[g for g in groups if g in('socks','holes','shorts','hand')]
    g=rng.choices(groups,[W[x] for x in groups])[0]; opts=G[g]
    if not rec and g=='socks': opts=[(c,a) for c,a in opts if 'socks_middle' in files(c,a)]
    c,ad=rng.choice(opts); f=files(c,ad); ch=''
    if rec:
        o=idx[p]*60; b13=a[o+13]; b11=a[o+11]; b12=a[o+12]
        if g=='holes':
            if (b13>>2)&3==2: b13&=~0x0c; ch='socks standard'
        elif g=='socks':
            want=1 if 'socks_long' in f else 2 if 'socks_short' in f else 0
            if (b13>>2)&3!=want: b13=(b13&~0x0c)|(want<<2); ch='socks '+('standard','long','short')[want]
        elif g=='wrist':
            if b11>>6==0: b11|=0xc0; ch='wrist tape both'
        elif g=='halfsleeve':
            if b13&3!=1: b13=(b13&~3)|1; ch='inners normal'
        elif g=='rollup':
            want=1 if ad.startswith('Short Sleeve') else 2
            if b12>>6!=want: b12=(b12&0x3f)|(want<<6); ch='sleeves '+('','short','long')[want]
        if ch: sync[ch]+=1
        a[o+13]=b13; a[o+11]=b11; a[o+12]=b12
    cnt[g]+=1; rows.append((p,NM.get(p,''),'GK' if gk else '',ad,c,'yes' if rec else 'no',ch))
new=txt if txt.endswith('\n') else txt+'\r\n'
new+=''.join(f"{p}={ad}\r\n" for p,_,_,ad,_,_,_ in rows)
assert '\r\n' in txt and new.startswith(txt.rstrip('\r\n'))
open(OUT+r"\config.txt",'wb').write(new.encode('utf-8'))
comp=zlib.compress(bytes(a),9); hh=bytearray(hdr); struct.pack_into('<II',hh,8,len(comp),len(a)); blob=bytes(hh)+comp
assert zlib.decompress(blob[16:])==bytes(a); open(OUT+r"\PlayerAppearance.bin",'wb').write(blob)
with open(OUT+r"\prdx_random_assignments.csv",'w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f); w.writerow(['player_id','name','gk','addon','category','has_appearance_record','kit_style_change']); w.writerows(rows)
print("groups",dict(cnt)); print("kit style changes",dict(sync)); print("config lines",len(have),"->",len(have)+len(rows),"BOM in original",raw[:3]==b'\xef\xbb\xbf')
print("appearance md5",hashlib.md5(blob).hexdigest()[:8]); print(rows[:5])
