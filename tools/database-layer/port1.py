import sys
sys.stdout.reconfigure(encoding='utf-8')
import sys, struct, zlib, hashlib, os
sys.path.insert(0, r"C:\Games\FL27_staging\admin_tools_20261120\tools")
import pesdb
R=pesdb.REC
L=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk"
OUT=r"C:\Games\FL27_staging\rebuild_20261121"
os.makedirs(OUT+r"\common\etc\pesdb",exist_ok=True)
os.makedirs(OUT+r"\boot-rotation",exist_ok=True)
# Player.bin
hg,dg=pesdb.load_raw(L+r"\_FL26Megapack\common\etc\pesdb\Player.bin")
ho,do=pesdb.load_raw(L+r"\FL27_Database\common\etc\pesdb\Player.bin")
oi={struct.unpack_from('<I',do,i*R+8)[0]:i for i in range(len(do)//R)}
out=bytearray(dg); n=0
for i in range(len(dg)//R):
    pid=struct.unpack_from('<I',dg,i*R+8)[0]
    if pid in oi:
        j=oi[pid]; out[i*R:(i+1)*R]=do[j*R:(j+1)*R]; n+=1
print("base records copied",n)
comp=zlib.compress(bytes(out),9); hdr=bytearray(hg); struct.pack_into('<II',hdr,8,len(comp),len(out))
blob=bytes(hdr)+comp
assert zlib.decompress(blob[16:])==bytes(out)
p=OUT+r"\common\etc\pesdb\Player.bin"; open(p,'wb').write(blob)
print("Player.bin replaced",n,"records; md5",hashlib.md5(blob).hexdigest(),len(blob))
# BootsList merge
def dz(p):
    r=open(p,'rb').read(); return r[:16], zlib.decompress(r[16:])
_,gb=dz(L+r"\_FL26Megapack\common\character0\model\character\boots\BootsList.bin")
giga={struct.unpack_from('<I',gb,i*8)[0]:gb[i*8:i*8+8] for i in range(len(gb)//8)}
def merge(src,dst):
    h,d=dz(src); ours={struct.unpack_from('<I',d,i*8)[0]:d[i*8:i*8+8] for i in range(len(d)//8)}
    m=dict(giga); m.update(ours)
    data=b''.join(m[k] for k in sorted(m))
    c=zlib.compress(data,9); hh=bytearray(h); struct.pack_into('<II',hh,8,len(c),len(data))
    b=bytes(hh)+c; assert zlib.decompress(b[16:])==data
    open(dst,'wb').write(b); return len(m), len(ours)
r=merge(L+r"\FL27_Boots\common\character0\model\character\boots\BootsList.bin", OUT+r"\BootsList.bin"); print("BootsList main",r)
for k in range(1,13):
    r=merge(L+r"\FL27_Boots\boot-rotation\BootsList_%02d.bin"%k, OUT+r"\boot-rotation\BootsList_%02d.bin"%k)
print("variants done, last",r)
