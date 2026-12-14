# FL27 tactics batch builder (Tactics chat). Builds from the LIVE Edit file; exits non-zero on any failed check.
import sys,struct,zlib,hashlib,random,unicodedata,collections,os
sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0,r"C:\Games\FL27_staging\admin_tools_20261120\tools")
import pescrypt,pesdb
import tactics_lib as L
# ZONE FIX 2026-11-25: attacking area byte is 0 = wide, 1 = centre (proven on Brentford stock bytes vs the in-game screen and a live Game Plan)
L.STYLE_VAL['zone']={'wide':0,'center':1}
T=r"C:\Games\FL27_staging\tactics_20261123"; OUT=T+r"\batch1"
LIVE=os.path.expanduser(r"~\Documents\SPGAME\Football Life\2027\save\EDIT00000000")
LC=r"C:\Games\SP Football Life 2027\SiderAddons\livecpk"
WPES=LC+r"\_FL26Megapack\common\etc\pesdb"; OPES=LC+r"\FL27_GigaPack_Overrides\common\etc\pesdb"
KEY=open(r"C:\Games\SP Football Life 2027\FL27 Admin Tools\reapply-after-build\FL_key.bin",'rb').read()
POS=L.POS; CODE=L.CODE; GK=('GK',52,3)
def die(m): print("FAILED:",m); sys.exit(1)
def asc(s): return unicodedata.normalize('NFKD',s).encode('ascii','ignore').decode().lower()
def sh(*p): return [GK]+list(p)
K_A=sh(('CB',64,10),('CB',40,10),('RB',90,13),('LB',14,13),('DMF',60,20),('DMF',44,20),('AMF',52,31),('RWF',90,38),('LWF',14,38),('CF',52,44))
K_B=sh(('CB',64,10),('CB',40,10),('RB',90,13),('LB',14,13),('DMF',58,20),('CMF',42,25),('AMF',54,31),('RWF',90,38),('LWF',14,38),('CF',52,44))
K_C=sh(('CB',64,10),('CB',40,10),('RB',90,13),('LB',14,13),('CMF',62,25),('DMF',46,19),('AMF',50,31),('RWF',90,38),('LWF',14,38),('CF',52,44))
I325V=sh(('CB',58,11),('CB',32,11),('RB',84,13),('DMF',40,22),('DMF',62,21),('AMF',36,33),('AMF',68,33),('RWF',96,41),('LWF',8,41),('CF',52,45))
I3241=sh(('CB',56,10),('CB',28,11),('RB',84,13),('DMF',42,23),('DMF',62,21),('AMF',38,34),('AMF',66,34),('RWF',98,41),('LWF',6,41),('CF',52,46))
I244=sh(('CB',64,12),('CB',40,12),('RMF',94,26),('LMF',10,27),('DMF',58,20),('DMF',44,22),('AMF',52,34),('SS',74,40),('SS',30,41),('CF',52,46))
I244b=sh(('CB',64,12),('CB',40,12),('RMF',92,28),('LMF',12,28),('DMF',58,21),('DMF',46,21),('SS',52,37),('RWF',86,41),('LWF',18,41),('CF',52,46))
I244s=sh(('CB',66,10),('CB',38,10),('RMF',92,22),('LMF',12,22),('DMF',60,18),('DMF',44,18),('AMF',56,33),('RWF',92,40),('SS',34,40),('CF',52,45))
I424=sh(('CB',62,11),('CB',42,11),('RB',92,15),('LB',12,15),('DMF',60,21),('DMF',44,21),('SS',58,39),('RWF',92,41),('LWF',12,41),('CF',46,45))
I424p=sh(('CB',62,11),('CB',42,11),('RB',90,15),('LMF',12,24),('DMF',60,20),('DMF',44,21),('AMF',54,33),('RWF',92,40),('LWF',14,41),('CF',48,45))
I4231w=sh(('CB',62,11),('CB',42,11),('RB',90,15),('LMF',10,26),('DMF',60,20),('DMF',44,20),('AMF',58,33),('RWF',92,39),('AMF',30,33),('CF',52,45))
I235=sh(('CB',66,11),('CB',38,11),('RMF',92,24),('LMF',12,24),('AMF',66,33),('DMF',52,20),('AMF',40,33),('RWF',94,41),('LWF',10,41),('CF',52,46))
I235u=sh(('CB',66,11),('CB',38,11),('RMF',94,27),('LMF',10,27),('AMF',64,32),('DMF',52,19),('AMF',44,34),('RWF',92,41),('SS',28,40),('CF',52,46))
I316=sh(('CB',72,11),('CB',32,11),('RMF',94,28),('LMF',10,28),('DMF',52,22),('CB',52,9),('AMF',52,33),('SS',70,40),('SS',34,40),('CF',52,46))
I325T=sh(('CB',60,10),('CB',36,11),('RB',84,12),('LMF',10,28),('DMF',58,21),('DMF',42,21),('AMF',62,33),('RWF',96,40),('AMF',34,33),('CF',52,45))
I4231f=sh(('CB',62,11),('CB',40,11),('RMF',92,25),('LB',14,15),('CMF',62,27),('DMF',48,19),('AMF',44,32),('RWF',90,39),('LWF',10,41),('CF',54,45))
I4231a=sh(('CB',64,11),('CB',40,11),('RMF',92,24),('LMF',12,24),('DMF',60,20),('DMF',44,20),('AMF',52,33),('RWF',88,40),('LWF',16,40),('CF',52,45))
I325N=sh(('CB',58,11),('CB',34,11),('RB',84,13),('LMF',10,29),('DMF',60,21),('DMF',44,21),('SS',52,38),('AMF',70,33),('AMF',36,33),('CF',52,46))
O442h=sh(('CB',62,14),('CB',42,14),('RB',88,15),('LB',16,15),('DMF',60,24),('DMF',44,24),('SS',60,39),('RMF',88,29),('LMF',16,29),('CF',44,41))
O442m=sh(('CB',62,11),('CB',42,11),('RB',88,13),('LB',16,13),('DMF',60,21),('DMF',44,21),('SS',58,36),('RMF',88,25),('LMF',16,25),('CF',46,40))
O4411=sh(('CB',62,10),('CB',42,10),('RB',88,12),('LB',16,12),('DMF',60,20),('DMF',44,20),('AMF',52,29),('RMF',88,24),('LMF',16,24),('CF',52,40))
Opress=sh(('CB',62,14),('CB',42,14),('RB',90,15),('LB',14,15),('DMF',60,24),('DMF',44,24),('SS',56,38),('RWF',86,36),('LWF',18,36),('CF',46,42))
K3421=sh(('CB',72,10),('CB',52,9),('CB',32,10),('RMF',92,24),('LMF',12,24),('DMF',60,20),('DMF',44,20),('AMF',66,32),('AMF',38,32),('CF',52,44))
ICHE=sh(('CB',76,12),('CB',52,9),('CB',28,12),('RMF',88,22),('LWF',8,41),('CMF',64,29),('DMF',46,20),('AMF',70,34),('SS',38,39),('CF',52,45))
O541=sh(('CB',70,10),('CB',52,9),('CB',34,10),('RB',90,13),('LB',14,13),('DMF',60,20),('DMF',44,20),('RMF',86,23),('LMF',18,23),('CF',52,40))
IFOR=sh(('CB',74,11),('CB',52,9),('CB',30,11),('RWF',96,40),('LWF',8,40),('DMF',60,21),('DMF',44,21),('AMF',66,34),('AMF',38,34),('CF',52,46))
O523=sh(('CB',70,10),('CB',52,9),('CB',34,10),('RB',90,13),('LB',14,13),('DMF',60,21),('DMF',44,21),('AMF',70,29),('AMF',34,29),('CF',52,41))
K352=sh(('CB',72,10),('CB',52,9),('CB',32,10),('RMF',92,25),('LMF',12,25),('DMF',52,19),('CMF',64,27),('CMF',40,27),('CF',62,44),('CF',42,44))
ILEE=sh(('CB',74,11),('CB',52,9),('CB',30,11),('RMF',94,30),('LMF',10,30),('DMF',52,20),('AMF',64,32),('AMF',40,32),('CF',62,46),('CF',42,45))
O532=sh(('CB',70,10),('CB',52,9),('CB',34,10),('RB',90,13),('LB',14,13),('DMF',52,18),('CMF',66,23),('CMF',38,23),('CF',60,41),('CF',44,41))
K541=sh(('CB',70,10),('CB',52,9),('CB',34,10),('RB',92,13),('LB',12,13),('CMF',60,23),('CMF',44,23),('RMF',88,27),('LMF',16,27),('CF',52,43))
IHUL=sh(('CB',72,11),('CB',52,9),('CB',32,11),('RMF',92,25),('LMF',12,25),('CMF',60,24),('CMF',44,24),('RWF',88,38),('LWF',16,38),('CF',52,45))
OHUL=sh(('CB',70,9),('CB',52,8),('CB',34,9),('RB',90,11),('LB',14,11),('DMF',60,18),('DMF',44,18),('RMF',86,21),('LMF',18,21),('CF',52,40))
MIR4=[0,2,1,4,3,6,5,7,9,8,10]
def mirror4(s):
    o=[(L.FLIP.get(s[j][0],s[j][0]),104-s[j][1],s[j][2]) for j in MIR4]; o[0]=GK; return o
S=L.S
# key in Team.bin name -> (schema, KO, IP, OOP, settings, preferred names by slot, join attack override)
CLUBS={
 'Arsenal':('B4',K_B,I325V,O442h,S('poss','short','wide','flex','front','wide','aggr',5,2,8,6,2,['ffb','tiki'],['gegen']),['raya','konsa','gabriel','timber','calafiori','rice','guimar','odegaard','madueke','tzolis','havertz'],['gabriel','konsa','calafiori']),
 'Aston Villa':('B4',K_A,I325N,O442m,S('poss','short','center','flex','front','middle','aggr',5,2,7,7,2,['ffb','tiki'],[]),['suzuki','lindel','torres','cash','maatsen','kamara','manzambi','mcginn','','','jackson'],None),
 'Bournemouth':('B4',K_A,I244b,O442h,S('counter','short','center','flex','front','middle','aggr',6,2,7,7,2,['afb'],['gegen']),['']*11,None),
 'Brentford':('B4',K_A,I424,O4411,S('counter','long','wide','maintain','front','wide','cons',7,2,5,8,2,['cross','hug'],['swarm']),['kelleher','ajer','van den berg','kayode','lewis-potter','yarmol','janelt','jensen','','schade','thiago'],None),
 'Brighton':('B4',mirror4(K_B),mirror4(I325V),O442h,S('poss','short','wide','flex','front','middle','aggr',5,2,8,6,2,['ffb','tiki'],['gegen']),['verbruggen','vuskovic','dunk','kadioglu','boscagli','ayari','gross','','gomez','de cuyper','kostoulas'],None),
 'Chelsea':('B3',K3421,ICHE,O541,S('poss','short','wide','flex','front','wide','cons',6,2,5,7,2,['hug'],['swarm']),['sanchez','james','lacroix','colwill','palestra','neto','caicedo','lavia','palmer','rogers','joao pedro'],None),
 'Coventry':('B4',K_A,I4231a,O442m,S('counter','long','wide','maintain','allout','middle','cons',7,2,4,9,3,['cross'],['swarm','deep']),['rushworth','mfuni','pinnock','van ewijk','dasilva','yirenkyi','torp','rudoni','sakamoto','gboho','awoniyi'],None),
 'Crystal Palace':('B4',K_A,I424p,O442m,S('counter','long','wide','maintain','front','wide','cons',7,2,5,8,2,['cross','hug'],['swarm']),['henderson','disasi','richards','khalaili','mitchell','wharton','','kamada','pino','mcneil','strand larsen'],None),
 'Everton':('B4',K_A,I4231w,O4411,S('counter','long','wide','maintain','allout','middle','cons',6,2,4,9,3,['cross'],['deep','swarm']),['pickford','tarkowski','branthwaite','rohl','mykolenko','hackney','garner','dewsbury','dibling','george','barry'],None),
 'Fulham':('B4',K_C,I235,O442h,S('poss','short','wide','flex','front','middle','aggr',5,2,7,7,2,['afb','tiki'],['gegen']),['leno','bassey','cuenca','castagne','robinson','iwobi','berge','king','bobb','palacios','gonzalo garc'],None),
 'Hull':('B3',K541,IHUL,OHUL,S('counter','long','wide','maintain','allout','middle','cons',7,1,3,10,3,['cross'],['deep','swarm']),['tzolakis','ajayi','egan','mendy','coyle','giles','crooks','slater','belloumi','stroud','mcburnie'],None),
 'Ipswich':('B4',K_A,I325T,O442m,S('counter','short','wide','flex','front','middle','cons',6,2,5,8,2,['wingrot'],['swarm']),['walton',"o'shea",'greaves','','davis','','','','','',''],None),
 'Leeds':('B3',K352,ILEE,O532,S('counter','long','center','maintain','front','middle','cons',6,2,5,8,2,['cross'],['swarm']),['','rodon','','struijk','bogle','gudmundsson','ampadu','stach','tanaka','calvert-lewin','okafor'],None),
 'Liverpool':('B4',K_A,I244,Opress,S('counter','short','center','flex','front','middle','aggr',6,3,7,7,2,['afb'],['gegen']),['alisson','','van dijk','frimpong','kerkez','gravenberch','mac allister','wirtz','szoboszlai','gakpo','isak'],None),
 'Manchester City':('B4',K_B,I3241,O442h,S('poss','short','wide','flex','front','middle','aggr',4,2,8,6,2,['ffb','tiki'],['gegen']),['donnarumma','dias','gvardiol','khusanov','reilly','rodri','foden','cherki','','doku','haaland'],None),
 'Manchester United':('B4',K_C,I235u,O442h,S('poss','short','wide','flex','front','middle','aggr',5,2,7,7,2,['afb'],['gegen']),['lammens','de ligt','martinez','dalot','dorgu','mainoo','tielemans','fernandes','mbeumo','','cunha'],None),
 'Newcastle':('B4',K_A,I316,Opress,S('counter','short','center','flex','front','middle','aggr',6,3,7,7,2,['afb'],['gegen']),['','thiaw','botman','dedic','hall','miley','gonzalez','','elanga','barnes',''],None),
 'Nottingham':('B3',K3421,IFOR,O523,S('counter','short','wide','maintain','front','wide','cons',6,2,5,8,2,['hug'],['swarm']),['sels','jair','milenkovic','murillo','munoz','williams','schlager','mcatee','gibbs-white','ndoye','delap'],None),
 'Sunderland':('B4',K_C,I4231f,O442m,S('counter','short','center','flex','front','middle','cons',6,2,5,8,2,['wingrot'],['swarm']),['roefs','mukiele','danso','hume','reinildo','sadiki','xhaka','le fee','','','brobbey'],None),
 'Tottenham':('B4',K_A,I244s,O442h,S('poss','short','center','flex','front','middle','aggr',5,2,7,7,2,['tiki','afb'],['gegen']),['kinsky','van hecke','van de ven','porro','robertson','tonali','mateus','maddison','kudus','marmoush','solanke'],None),
}
import glob
for _sf in sorted(glob.glob(T+r'\scripts\specs_*.py')): exec(open(_sf,encoding='utf-8-sig').read())
BLO={'CB':7,'LB':7,'RB':7,'DMF':16,'CMF':16,'LMF':16,'RMF':16,'AMF':26,'SS':35,'LWF':35,'RWF':35,'CF':40}
BHI={'CB':15,'LB':15,'RB':15,'DMF':25,'CMF':34,'LMF':34,'RMF':34,'AMF':34,'SS':47,'LWF':47,'RWF':47,'CF':47}
def fb_ok(s):
    cb=[y for p,x,y in s if p=='CB']; fb=[y for p,x,y in s if p in('LB','RB')]
    return not cb or not fb or min(fb)>=max(cb)
def ok_shape(s,ko):
    return all(L.valid(*p) for p in s) and len({(x,y) for _,x,y in s})==11 and fb_ok(s) and all(L.step_ok(ko[i][0],s[i][0]) for i in range(11))
def shift(s,dy):
    o=[GK]
    for p,x,y in s[1:]: o.append((p,x,min(max(y+dy,BLO[p]),BHI[p])))
    cb=[y for p,x,y in o if p=='CB']
    if cb: o=[(p,x,max(y,max(cb))) if p in('LB','RB') else (p,x,y) for p,x,y in o]
    return o
def jitter(s,ko,rng,ax,ay):
    o=list(s)
    for i in range(1,11):
        p,x,y=o[i]; c=(p,x+rng.randint(-ax,ax),y+rng.randint(-ay,ay)); t=list(o); t[i]=c
        if ok_shape(t,ko): o=t
    return o
def presets(tid,ko,ip,oop,st):
    rng=random.Random(tid*7919)
    ko=jitter(ko,ko,rng,1,0); ip=jitter(ip,ko,rng,2,1); oop=jitter(oop,ko,rng,2,1)
    d=dict(st); dl=st['dl']
    d.update(dl=max(2,dl-2 if dl>=5 else dl-1),cp=min(10,st['cp']+1),na=1,nd=3,press='cons',posn='maintain',ai=st['ai'][:1])
    d['defs']='allout' if d['dl']<=4 else 'front'; d['di']=['deep','swarm'] if d['dl']<=4 else ['swarm']
    if d['defs']=='allout': d['cp']=max(d['cp'],9)
    a=dict(st); a.update(dl=min(10,dl+1),na=3,nd=2,sr=max(1,st['sr']-1),cp=max(1,st['cp']-1),posn='flex')
    if a['dl']>=7: a.update(press='aggr',defs='front',di=['gegen'])
    elif a['dl']>=5 and a['defs']=='allout': a.update(defs='front',di=['swarm'])
    return [(ko,ip,oop,st),(ko,ip,shift(oop,-3),d),(ko,shift(ip,1),oop,a)]
def enc_preset(blk,p,ko,ip,oop,st):
    o=4+160*p
    for f,s in enumerate((ko,ip,oop)):
        fo=o+33*f
        for k,(pos,x,y) in enumerate(s): blk[fo+k]=CODE[pos]; blk[fo+11+2*k]=y; blk[fo+12+2*k]=x
    for i,k in enumerate(L.STYLE_ORDER): blk[o+99+i]=L.STYLE_VAL[k][st[k]]
    ai=[L.ATK[a] for a in st['ai']]+[0,0]; di=[L.DEF[x] for x in st['di']]+[0,0]
    for k,v in enumerate(ai[:2]+di[:2]): blk[o+108+8*k]=v; blk[o+108+8*k+4]=0
    blk[o+140:o+145]=bytes([st['sr'],st['na'],st['dl'],st['cp'],st['nd']]); blk[o+156]=1
src=open(r"C:\Games\FL27_staging\rebuild_20261121\scripts\fa1.py",encoding='utf-8-sig').read()
exec("import struct\n"+src[src.index("ORDER="):src.index("PL={}")])
h,pd=pesdb.load_raw(OPES+r"\Player.bin"); PLY={}
for i in range(len(pd)//pesdb.REC):
    v=pesdb.rec_int(pd,i); pid=struct.unpack_from('<I',pd,i*pesdb.REC+8)[0]
    ab=[pesdb.get_bits(v,pesdb.ABILITY_BITS[k],6)+40 for k in ORDER]; pi=pesdb.get_bits(v,434,4); pi=pi if pi<13 else 5
    PLY[pid]=dict(ovr=ovr(ab,pi,pesdb.get_bits(v,462,2)+1),pos=POS[pi],name=pesdb.player_name(pd,i),air=ab[ORDER.index('header')]*2+ab[ORDER.index('jump')]+ab[ORDER.index('phys_cont')],
                  play={k:pesdb.get_bits(v,b,2) for k,b in pesdb.POS_BITS.items()})
LINE={'GK':0,'CB':1,'LB':1,'RB':1,'DMF':2,'CMF':2,'LMF':2,'RMF':2,'AMF':2,'LWF':3,'RWF':3,'SS':3,'CF':3}
def fit(pl,role):
    if pl['pos']==role: return 0
    if role=='GK' or pl['pos']=='GK': return 60
    a=pl['play'].get(role,0)
    if a>=2: return 2
    if a==1: return 4
    return 8 if LINE[pl['pos']]==LINE[role] else 25
def pick(roster,ko,pref):
    used=set(); xi=[None]*11
    for s in sorted(range(11),key=lambda s:(s!=0,0 if pref[s] else 1)):
        role=ko[s][0]; best=None; alt=None if any(q[0] in('RB','LB') for q in ko) else {'RMF':'RB','LMF':'LB'}.get(role)
        for idx,pid in enumerate(roster):
            if idx in used or pid not in PLY: continue
            pl=PLY[pid]; ft=min(fit(pl,role)+4,fit(pl,alt)) if alt else fit(pl,role); sc=pl['ovr']-ft+(8 if pref[s] and pref[s] in asc(pl['name']) and ft<25 else 0)
            if best is None or sc>best[0]: best=(sc,idx)
        if best is None: return None
        xi[s]=best[1]; used.add(best[1])
    return xi
# ---- v2 (2026-11-24): presets 2 and 3 get their own formations, not only a deeper or higher copy ----
XR={'CB':(14,92),'LB':(5,20),'RB':(84,99),'DMF':(27,80),'CMF':(18,91),'LMF':(5,20),'RMF':(84,99),'AMF':(21,83),'LWF':(5,20),'RWF':(84,99),'SS':(8,97),'CF':(22,82)}
def put(role,x,y): return (role,min(max(x,XR[role][0]),XR[role][1]),min(max(y,BLO[role]),BHI[role]))
def apart(s):
    seen=set(); o=[]
    for p,x,y in s:
        while (x,y) in seen: x+=4 if x<52 else -4
        seen.add((x,y)); o.append((p,x,y))
    return o
def cby(s,base):
    cbs=sorted(x for p,x,y in s if p=='CB')
    return lambda x: base-1 if len(cbs)==3 and x==cbs[1] else base
def defensive(ko,high):
    cf=[i for i in range(1,11) if ko[i][0]=='CF']; ko=list(ko)
    if len(cf)==2: j=max(cf,key=lambda i:ko[i][1]); ko[j]=('AMF',ko[j][1],30)
    roles=[p for p,_,_ in ko]; m={'RWF':'RMF','LWF':'LMF','AMF':'CMF','SS':'AMF'}
    if 'RB' not in roles: m['RMF']='RB'
    if 'LB' not in roles: m['LMF']='LB'
    KY={'RB':13,'LB':13,'RMF':26,'LMF':26,'CMF':24,'AMF':30}
    k=[GK]+[put(m[p],x,KY[m[p]]) if p in m else (p,x,y) for p,x,y in ko[1:]]; conv=[i for i in range(1,11) if ko[i][0]=='AMF']
    IY={'CB':11,'RB':14,'LB':14,'DMF':20,'CMF':26,'RMF':30,'LMF':30,'AMF':31,'SS':38,'RWF':38,'LWF':38,'CF':45}
    c=cby(k,11); ip=[GK]+[put('AMF',x,30) if i in conv else put(p,x,c(x) if p=='CB' else IY[p]) for i,(p,x,y) in enumerate(k) if i]
    d=2 if high else 0; OY={'CB':8+d,'RB':10+d,'LB':10+d,'DMF':17+d,'CMF':21+d,'RMF':20+d,'LMF':20+d,'AMF':27,'SS':36,'RWF':36,'LWF':36,'CF':40}
    c=cby(k,8+d); oop=[GK]+[put(p,x+(4 if p=='RB' and x>90 else -4 if p=='LB' and x<14 else 0)*0,c(x) if p=='CB' else OY[p]) for p,x,y in k[1:]]
    return apart(k),apart(ip),apart(oop)
def attacking(ko,ip,high):
    k=list(ko); ss=[]; cm=[]
    for i in range(1,11):
        if ko[i][0]=='AMF' and L.step_ok('SS',ip[i][0]): k[i]=put('SS',ko[i][1],37); ss.append(i)
    dm=sorted([i for i in range(1,11) if ko[i][0]=='DMF'],key=lambda i:ko[i][1])
    if len(dm)>=2:
        for i in dm:
            if L.step_ok('CMF',ip[i][0]): k[i]=put('CMF',ko[i][1],26); cm.append(i); break
    wd=[]
    if not any(p=='AMF' for p,_,_ in ko):
        for i in range(1,11):
            w={'RMF':'RWF','LMF':'LWF'}.get(ko[i][0])
            if w and L.step_ok(w,ip[i][0]): k[i]=put(w,ko[i][1],37); wd.append(i)
        if not wd:
            c2=sorted([i for i in range(1,11) if ko[i][0]=='CMF' and L.step_ok('SS',ip[i][0])],key=lambda i:-ko[i][1])
            if c2: k[c2[0]]=put('SS',ko[c2[0]][1],37); ss.append(c2[0])
    a=shift(ip,1)
    for i in wd:
        if a[i][0] in('RMF','LMF'): a[i]=put(k[i][0],a[i][1],40)
    for i in ss:
        if a[i][0]=='AMF': a[i]=put('SS',a[i][1],39)
    for i in cm:
        if a[i][0]=='DMF': a[i]=put('CMF',a[i][1],27)
    d=0 if high else -2; OY={'CB':14+d,'RB':15+d,'LB':15+d,'DMF':24+d,'CMF':27+d,'RMF':30+d,'LMF':30+d,'AMF':31+d,'RWF':36,'LWF':36,'SS':38,'CF':42}
    c=cby(k,14+d); o=[GK]+[put(p,x,c(x) if p=='CB' else OY[p]) for p,x,y in k[1:]]
    return apart(k),apart(a),apart(o)
_v1=presets
def presets(tid,ko,ip,oop,st):
    base=_v1(tid,ko,ip,oop,st); out=[base[0]]; mk,mi,mo,_=base[0]
    for n,(shp,old) in enumerate(((defensive(mk,base[1][3]['dl']>=5),base[1]),(attacking(mk,mi,base[2][3]['dl']>=7),base[2]))):
        if all(ok_shape(x,shp[0]) for x in shp): out.append((shp[0],shp[1],shp[2],old[3]))
        else: print("note: preset",n+2,"of team",tid,"kept the v1 shapes"); out.append(old)
    return out
def label(s):
    c=collections.Counter('D' if p in('CB','LB','RB') else 'M' if p in('DMF','CMF','LMF','RMF','AMF') else 'F' for p,_,_ in s[1:]); return "%d-%d-%d"%(c['D'],c['M'],c['F'])
raw=open(LIVE,'rb').read(); print("live EDIT md5",hashlib.md5(raw).hexdigest())
dec=pescrypt.decrypt(raw,KEY); ed=bytearray(dec['data']); orig=bytes(ed)
if pescrypt.encrypt(dec,KEY)!=raw: die("EDIT does not round-trip")
TB,TS=0xA09880,0x274; RB,RS=0x9D4648,0x11C; nt,=struct.unpack_from('<H',ed,100)
ids=[struct.unpack_from('<I',ed,TB+t*TS)[0] for t in range(nt)]
tm=zlib.decompress(open(WPES+r"\Team.bin",'rb').read()[16:]); R=1532
TEAM={struct.unpack_from('<I',tm,k*R+8)[0]:tm[k*R+368:k*R+438].split(b'\0')[0].decode('utf8','replace') for k in range(len(tm)//R)}
auto_fill()
built={}; report=[]; dbonly=[]
for key,(schema,ko,ip,oop,st,pref,jo) in CLUBS.items():
    m=[key] if isinstance(key,int) else [t for t,n in TEAM.items() if (n.startswith(key) or n.startswith('AFC '+key)) and t in ids and t<71000 and 'Under' not in n and 'U2' not in n and 'U1' not in n]
    if len(m)!=1: die("club match %s -> %s"%(key,[(t,TEAM[t]) for t in m]))
    tid=m[0]; ps=presets(tid,ko,ip,oop,st)
    if tid not in ids:
        for p,(a,b,c,s) in enumerate(ps):
            for x in (a,b,c):
                if not ok_shape(x,a): die('%s preset %d invalid'%(key,p+1))
        built[tid]=(key,ps,None,None,None); dbonly.append(tid); continue
    t=ids.index(tid); blk=bytearray(ed[TB+t*TS:TB+(t+1)*TS])
    for p,(a,b,c,s) in enumerate(ps):
        for nm,x in (('ko',a),('ip',b),('oop',c)):
            if not ok_shape(x,a): die("%s preset %d %s invalid %s"%(key,p+1,nm,x))
        if s['press']=='aggr' and s['dl']<7: die("%s p%d aggressive with low line"%(key,p+1))
        if s['dl']<=4 and s['defs']!='allout': die("%s p%d low line without all-out"%(key,p+1))
        enc_preset(blk,p,a,b,c,s)
    roster=list(struct.unpack_from('<40I',ed,RB+t*RS+4)); n=len([x for x in roster if x])
    xi=pick(roster[:n],ps[0][0],pref)
    if (xi is None or PLY[roster[xi[0]]]['pos']!='GK') and tid in AUTO: xi=list(blk[484:495])
    if xi is None or roster[xi[0]] not in PLY or PLY[roster[xi[0]]]['pos']!='GK': die("%s XI pick"%key)
    old=list(blk[484:524]); rest=[i for i in old if i not in xi]; new=xi+rest
    if sorted(new)!=sorted(old) or len(new)!=40: die("%s lineup not a permutation"%key)
    blk[484:524]=bytes(new)
    if jo:
        ja=[next((i for i in xi if j in asc(PLY[roster[i]]['name'])),None) for j in jo]
        if None in ja: die("%s join attack names %s"%(key,ja))
    else:
        cbs=sorted([xi[s] for s in range(1,11) if ps[0][0][s][0]=='CB'],key=lambda i:-PLY[roster[i]]['air'])[:2]
        oth=sorted([i for i in xi[1:] if i not in cbs],key=lambda i:-PLY[roster[i]]['air'])
        ja=(cbs+oth)[:3]
    blk[530:533]=bytes(ja); blk[537]=1
    ed[TB+t*TS:TB+(t+1)*TS]=blk; built[tid]=(key,ps,xi,ja,roster)
    report.append("%-22s %s | presets %s | %s | join: %s"%(TEAM[tid],schema," / ".join(label(q[0])+">"+label(q[1])+">"+label(q[2]) for q in ps),", ".join(ps[0][0][s][0]+" "+PLY[roster[xi[s]]]['name'].split()[-1] for s in range(11)),", ".join(PLY[roster[i]]['name'].split()[-1] for i in ja)))
print('database-only clubs (not in the Edit file):',len(dbonly))
diff=[i for i in range(len(ed)) if ed[i]!=orig[i]]
okd=all(TB<=i<TB+nt*TS and ids[(i-TB)//TS] in built for i in diff)
print("bytes changed",len(diff),"all inside the built clubs' tactics blocks:",okd)
if not okd: die("stray change")
dec['data']=bytes(ed); outb=pescrypt.encrypt(dec,KEY)
if pescrypt.decrypt(outb,KEY)['data']!=bytes(ed): die("re-decrypt")
def ld(p):
    r=open(p,'rb').read(); return r[:16],zlib.decompress(r[16:])
def pk(hh,d):
    c=zlib.compress(d,9); x=bytearray(hh); struct.pack_into('<II',x,8,len(c),len(d)); b=bytes(x)+c
    if zlib.decompress(b[16:])!=d: die("zlib")
    return b
ht,tac=ld(WPES+r"\Tactics.bin"); hf,tf=ld(WPES+r"\TacticsFormation.bin")
TR=[list(struct.unpack_from('<III',tac,i*12)) for i in range(len(tac)//12)]
FR=[list(struct.unpack_from('<IB3xBBBx',tf,i*12)) for i in range(len(tf)//12)]
if b''.join(struct.pack('<III',*r) for r in TR)!=tac or b''.join(struct.pack('<IB3xBBBx',*r) for r in FR)!=tf: die("db round trip")
BIT={'posn':23,'atk':25,'press':26,'contain':27,'zone':28,'defs':29,'build':30}
tidmap={}
for r in TR:
    if r[1] in built:
        p=(r[2]>>24)&1; st=built[r[1]][1][p][3]; v=r[2]&~0xfff
        v|=(st['cp']-1)|((st['sr']-1)<<4)|((st['dl']-1)<<8)
        for k,b in BIT.items(): v=(v&~(1<<b))|(L.STYLE_VAL[k][st[k]]<<b)
        r[2]=v; tidmap[r[0]]=(r[1],p)
if len(tidmap)!=2*len(built): die("db presets found %d"%len(tidmap))
n=0
for r in FR:
    if r[0] in tidmap:
        team,p=tidmap[r[0]]; ph,s=r[4]>>4,r[4]&15; pos,x,y=built[team][1][p][ph][s]; r[1],r[2],r[3]=CODE[pos],y,x; n+=1
if n!=66*len(built): die("db formation rows %d"%n)
bt=pk(ht,b''.join(struct.pack('<III',*r) for r in TR)); bf=pk(hf,b''.join(struct.pack('<IB3xBBBx',*r) for r in FR))
for nm,b in (("EDIT00000000",outb),("Tactics.bin",bt),("TacticsFormation.bin",bf)):
    open(OUT+"\\"+nm,'wb').write(b); print(nm,hashlib.md5(b).hexdigest(),len(b))
open(OUT+r"\count.txt","w").write(",".join(str(x) for x in built)); open(OUT+r"\report.txt",'w',encoding='utf-8').write("\n".join(report)); print("\n".join(report))
