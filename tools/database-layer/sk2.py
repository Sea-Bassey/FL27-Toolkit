import sys
sys.stdout.reconfigure(encoding='utf-8')
import sys, struct, zlib, hashlib
sys.path.insert(0, r"C:\Games\FL27_staging\admin_tools_20261120\tools")
import pesdb
O=r"C:\Games\FL27_staging\rebuild_20261121"
SET={156993:(511,493),177913:(516,)}
for src,dst in ((O+r"\Player_override_values.bin",O+r"\Player_override_values_cards.bin"),(r"C:\Games\SP Football Life 2027\SiderAddons\livecpk\FL27_Database\common\etc\pesdb\Player.bin",O+r"\Player_database_cards.bin")):
    h,d=pesdb.load_raw(src); idx={struct.unpack_from('<I',d,i*312+8)[0]:i for i in range(len(d)//312)}
    for pid,bits in SET.items():
        for b in bits: pesdb.set_bits(d,idx[pid],b,1,1)
        print(pid,pesdb.player_name(d,idx[pid]),[pesdb.get_bits(pesdb.rec_int(d,idx[pid]),b,1) for b in bits])
    c=zlib.compress(bytes(d),9); hh=bytearray(h); struct.pack_into('<II',hh,8,len(c),len(d)); blob=bytes(hh)+c
    assert zlib.decompress(blob[16:])==bytes(d); open(dst,'wb').write(blob); print(dst[-35:],hashlib.md5(blob).hexdigest())
