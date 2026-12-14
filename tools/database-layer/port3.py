import sys
sys.stdout.reconfigure(encoding='utf-8')
import sys, struct, zlib, hashlib, os, json
sys.path.insert(0, r"C:\Games\FL27_staging\admin_tools_20261120\tools")
import pescrypt as pc, pesdb, pes21_players as P
import importlib.util
KEY=open(r"C:\Games\SP Football Life 2027\FL27 Admin Tools\reapply-after-build\FL_key.bin",'rb').read()
S=os.path.expanduser(r"~\Documents\SPGAME\Football Life\2027")
LC=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk"
OUT=r"C:\Games\FL27_staging\rebuild_20261121"; os.makedirs(OUT,exist_ok=True)
old=pc.decrypt(open(S+r"\save_no-world\EDIT00000000",'rb').read(),KEY)['data']
lay,_=P._field_offsets(old)
R=312
STYLE_BIT=155
DBSTYLE=['None','Goal Poacher','Dummy Runner','Fox in the Box','Prolific Winger','Classic No. 10','Hole Player','Box to Box','Anchor Man','The Destroyer','Extra Frontman','Offensive Fullback','Defensive Fullback','Target Man','Creative Playmaker','Build Up','Offensive Goalkeeper','Defensive Goalkeeper','Roaming Flank','Crossing Specialist','Orchestrator','Fullback Finisher']
EDITSTYLE=['None','Goal Poacher','Dummy Runner','Fox in the Box','Target Man','Creative Playmaker','Prolific Winger','Roaming Flank','Crossing Specialist','Classic No. 10','Hole Player','Box to Box','The Destroyer','Orchestrator','Anchor Man','Offensive Fullback','Fullback Finisher','Defensive Fullback','Build Up','Extra Frontman','Offensive Goalkeeper','Defensive Goalkeeper']
CARD={0:519,28:523,1:485,4:528,5:525,30:500,6:495,7:527,39:518,8:513,32:494,33:499,9:524,10:505,12:507,40:487,13:484,14:483,16:515,17:488,18:490,35:496,19:521,20:522,36:501,37:502,21:491,22:504,38:503,24:530,25:492,27:486}
COM={0:489,1:531,2:526,3:510,4:529,5:447,6:520}
POSB={'GK':350,'CB':468,'LB':318,'RB':474,'DMF':414,'CMF':456,'LMF':466,'RMF':460,'AMF':464,'LWF':472,'RWF':476,'SS':478,'CF':470}
FIX={'reg_pos':(434,4),'form':(438,3),'weak_use':(454,2),'weak_acc':(462,2),'injury':(458,2),'play_attit':(382,2),'star':(451,3)}
MOT={'mo_armd':(426,4),'mo_armr':(430,4),'mo_ck':(422,4),'mo_fk':(123,5),'mo_hunchd':(441,3),'mo_hunchr':(448,3),'mo_pk':(444,3),'mo_drib':(480,2)}
def port(pbpath):
    h,d=pesdb.load_raw(pbpath); d=bytearray(d)
    DB={struct.unpack_from('<I',d,i*R+8)[0]:i for i in range(len(d)//R)}
    log=[]; unmapped_cards=set()
    for k in range(struct.unpack_from('<H',old,96)[0]):
        p=P.parse_player(old,124+k*R,lay); pid=p['id']
        if pid not in DB: log.append((pid,'not in Player.bin')); continue
        i=DB[pid]; before=bytes(d[i*R:(i+1)*R]); ch=[]
        def setf(name,bit,w,val):
            cur=pesdb.get_bits(pesdb.rec_int(d,i),bit,w)
            if cur!=val: pesdb.set_bits(d,i,bit,w,val); ch.append(name)
        for a,b in pesdb.ABILITY_BITS.items(): setf(a,b,6,max(0,min(63,p[a]-40)))
        for n,(b,w) in FIX.items(): setf(n,b,w,p[n])
        for n,b in POSB.items(): setf('pos_'+n,b,2,p['pos_'+n])
        for n,(b,w) in MOT.items(): setf(n,b,w,p[n])
        st=EDITSTYLE[p['play_style']] if p['play_style']<len(EDITSTYLE) else None
        if p['b_edit_style'] and st is not None: setf('play_style',STYLE_BIT,5,DBSTYLE.index(st))
        if p['b_edit_skill']:
          for sid,b in CARD.items(): setf('skill_%d'%sid,b,1,p['skill_%d'%sid])
        for s in range(41):
            if p['b_edit_skill'] and s not in CARD and p.get('skill_%d'%s): unmapped_cards.add((pid,s))
        if p['b_edit_com']:
          for c,b in COM.items(): setf('com_%d'%c,b,1,p['com_%d'%c])
        log.append((pid,pesdb.player_name(d,i),ch))
    return h,d,log,unmapped_cards
res={}
for tag,path in (('override',r"C:\Games\FL27_staging\rebuild_20261121\common\etc\pesdb\Player.bin"),('database',LC+r"\FL27_Database\common\etc\pesdb\Player.bin")):
    h,d,log,un=port(path)
    comp=zlib.compress(bytes(d),9); hh=bytearray(h); struct.pack_into('<II',hh,8,len(comp),len(d)); blob=bytes(hh)+comp
    assert zlib.decompress(blob[16:])==bytes(d)
    open(OUT+"\\Player_%s.bin"%tag,'wb').write(blob)
    changed=[l for l in log if len(l)==3 and l[2]]
    print(tag,"players",len(log),"changed",len(changed),"md5",hashlib.md5(blob).hexdigest())
    res[tag]=log
    if tag=='override':
        import collections; c=collections.Counter(f for l in changed for f in l[2]); print(" fields changed:",c.most_common(40))
        print(" unmapped skill cards (pid,id):",sorted(un))
        print(" sample:",[(l[1],l[2][:6]) for l in changed[:12]])
json.dump(res,open(OUT+"\\port_log.json",'w'),default=str)

