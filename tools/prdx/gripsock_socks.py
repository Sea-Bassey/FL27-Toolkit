import sys,re,os,struct,zlib,collections,csv,hashlib
sys.stdout.reconfigure(encoding='utf-8')
SA=r"C:\Games\SP Football Life 2027\SiderAddons"; P=SA+r"\content\prdx"; OUT=r"C:\Games\FL27_staging\prdx_gripsock_20261124"
AP=SA+r"\livecpk\FL27_Database\common\character0\model\character\appearance\PlayerAppearance.bin"
cat={}
for l in open(P+r"\categories.txt",encoding='utf-8',errors='replace'):
    l=l.strip()
    if l and not l.startswith('#') and '=' in l: a,b=l.rsplit('=',1); cat[a]=b
SOCKCATS=('Socks Regular Shinpads','Socks Small Shinpads','Socks Micro Shinpads','Socks Without Shinpad')
def model(a):
    d=os.path.join(P,'addon',cat[a],a,'#Win'); f={x[:-4] for x in os.listdir(d)}
    return 1 if 'socks_long' in f else 2 if 'socks_short' in f else 0
def grip(a):
    if cat.get(a,'').startswith('Gripper Socks_'): return a.split('_')[0]
    m=re.match(r'Wrist Tape \w+_(?:Solid|TruSox) Grip Sock (Low|Medium|Long)$',a)
    return m.group(1) if m else None
LOWOF={'Socks Regular Shinpads':'Low_Regular Shinpads','Socks Small Shinpads':'Low_Small Shinpads','Socks Micro Shinpads':'Low_Micro Shinpads','Socks Without Shinpad':'Low V1_Without Shinpad'}
raw=open(P+r"\config.txt",'rb').read(); assert raw[:3]!=b'\xef\xbb\xbf'; txt=raw.decode('utf-8')
r=open(AP,'rb').read(); hdr=r[:16]; a=bytearray(zlib.decompress(r[16:])); idx={struct.unpack_from('<I',a,i*60)[0]:i for i in range(len(a)//60)}
out=[]; st=collections.Counter(); rows=[]
for line in txt.split('\r\n'):
    m=re.match(r'^(\d+)=(.*)$',line)
    if not m: out.append(line); continue
    pid=int(m.group(1)); ad=m.group(2).split(',')
    gs=[grip(x) for x in ad if grip(x)]
    if not gs: out.append(line); continue
    g='Long' if 'Long' in gs else 'Medium' if 'Medium' in gs else 'Low'
    socks=[x for x in ad if cat.get(x) in SOCKCATS]; rec=pid in idx; what=''
    if socks:
        s=socks[0]
        if g!='Low' and re.match(r'(Short|Very Short)',s):
            new=LOWOF[cat[s]]; ad[ad.index(s)]=new; what='sock changed %s -> %s'%(s,new); st['clash fixed']+=1; s=new
        else: st['already had a fitting sock']+=1
    else:
        cur=(a[idx[pid]*60+13]>>2)&3 if rec else 0
        s='Long_Regular Shinpads' if cur==1 else 'Medium_Regular Shinpads' if cur!=2 else ('Short V1_Regular Shinpads' if g=='Low' else 'Low_Regular Shinpads')
        ad.append(s); what='sock added '+s; st['sock added: '+s]+=1
    if rec:
        o=idx[pid]*60+13; b=a[o]; want=model(s); nb=(b&~0x0c)|(want<<2)|0x80
        if nb!=b:
            if (b>>2)&3!=want: st['kit style: sock length synced']+=1
            if not b&0x80: st['kit style: ankle taping switched on']+=1
            a[o]=nb
    else: st['no appearance record (GigaPack player)']+=1
    if what: rows.append((pid,g,what))
    out.append('%d=%s'%(pid,','.join(ad)))
new='\r\n'.join(out); assert new.count('\r\n')==txt.count('\r\n')
open(OUT+r"\config.txt",'wb').write(new.encode('utf-8'))
comp=zlib.compress(bytes(a),9); hh=bytearray(hdr); struct.pack_into('<II',hh,8,len(comp),len(a)); blob=bytes(hh)+comp
assert zlib.decompress(blob[16:])==bytes(a); open(OUT+r"\PlayerAppearance.bin",'wb').write(blob)
with open(OUT+r"\gripsock_changes.csv",'w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f); w.writerow(['player_id','grip_height','change']); w.writerows(rows)
for k,v in sorted(st.items()): print(v,k)
print('lines changed',len(rows),'appearance md5',hashlib.md5(blob).hexdigest()[:8])
print([l for l in out if l.startswith('174145=')])
