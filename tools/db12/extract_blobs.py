import mmap,zlib,struct,os,hashlib,glob
out=r"C:\Games\FL27_staging\db12_20261123\raw"; os.makedirs(out,exist_ok=True)
f=open(r"C:\Games\SP Football Life 2027\download\data_s26272.cpk",'rb'); m=mmap.mmap(f.fileno(),0,access=mmap.ACCESS_READ)
pos=0;n=0
while True:
    i=m.find(b'WESYS',pos)
    if i<0: break
    pos=i+5; s=i-3
    cs,ds=struct.unpack_from('<II',m,s+8)
    try:
        d=zlib.decompress(m[s+16:s+16+cs])
    except Exception as e:
        continue
    if len(d)!=ds: continue
    n+=1; open(os.path.join(out,"blob_%03d_%d.bin"%(n,ds)),'wb').write(m[s:s+16+cs]); print(n,hex(s),cs,ds,hashlib.md5(d).hexdigest()[:8])
print('blobs',n)
print('--- baseline')
for p in glob.glob(os.path.expanduser(r"~\Documents\FL26 tools\FL27_baseline_2026-11-09\common\etc\pesdb\*.bin")):
    r=open(p,'rb').read(); d=zlib.decompress(r[16:]); print(os.path.basename(p),len(d),hashlib.md5(d).hexdigest()[:8])
