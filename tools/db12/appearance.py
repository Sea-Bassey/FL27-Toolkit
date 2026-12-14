import sys,zlib,struct,glob,os,json,hashlib,shutil,time
RW=r"C:\Games\FL27_staging\db12_20261123\raw"; F=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk\FL27_Database\common\character0\model\character\appearance\PlayerAppearance.bin"
bk=os.path.join(os.path.expanduser("~"),"Documents","FL27-backups","admin","(%s)-db12-appearance"%time.strftime("%Y-%m-%d_%H%M")); os.makedirs(bk,exist_ok=True); shutil.copy2(F,bk)
r=open(F,'rb').read(); h=r[:16]; d=zlib.decompress(r[16:]); n=zlib.decompress(open(glob.glob(os.path.join(RW,"blob_004_*.bin"))[0],'rb').read()[16:])
add=set(json.load(open(r"C:\Games\FL27_staging\rebuild_20261121\db12_new_ids.json"))["added"])
have={struct.unpack_from('<I',d,i*60)[0] for i in range(len(d)//60)}
recs=[d[i*60:(i+1)*60] for i in range(len(d)//60)]+[n[i*60:(i+1)*60] for i in range(len(n)//60) if struct.unpack_from('<I',n,i*60)[0] in add-have]
recs.sort(key=lambda x:struct.unpack_from('<I',x,0)[0]); data=b''.join(recs); c=zlib.compress(data,9); hh=bytearray(h); struct.pack_into('<II',hh,8,len(c),len(data)); b=bytes(hh)+c
assert zlib.decompress(b[16:])==data; open(F,'wb').write(b); print('appearance records',len(d)//60,'->',len(recs),'md5',hashlib.md5(b).hexdigest()[:8],'backup',bk)
