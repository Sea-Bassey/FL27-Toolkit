# Offline test: runs the Lua decoder under LuaJIT (lupa) against the jul27 dump and compares every field
# with an independent Python decode, for every club slot.
import sys,struct
import lupa.luajit21 as lj
D=open(r"C:\Games\SP Football Life 2027\SiderAddons\modules\fl27_dump_jul27.bin",'rb').read()
OFF_TEAMS,TS,BASE=0x4942170,0x690,0x56135AC
L=lj.LuaRuntime(encoding=None,unpack_returned_tuples=True)
src=open(r"C:\Games\FL27_staging\tactics_20261123\decoder\fl27_tactics_decode.lua",'rb').read()
if src.startswith(b'\xef\xbb\xbf'): src=src[3:]
mod=L.execute(src)
reads=[]
def rd(a,n): a=int(a); n=int(n); reads.append((a,n)); return D[a:a+n]
def count():
    k=0
    while struct.unpack_from('<I',D,OFF_TEAMS+k*TS)[0]%16384==k and struct.unpack_from('<I',D,OFF_TEAMS+k*TS)[0]>=16384: k+=1
    return k
nt=count(); tac=mod[b'make_tactics'](rd,0,OFF_TEAMS,TS,lambda: nt,BASE)
P=['GK','CB','LB','RB','DMF','CMF','LMF','RMF','AMF','LWF','RWF','SS','CF']
bad=0; done=0
for k in range(nt):
    tid=struct.unpack_from('<I',D,OFF_TEAMS+k*TS)[0]>>14
    t,err=tac(tid)
    if t is None: print("FAIL",tid,err); bad+=1; continue
    r=D[BASE+k*600:BASE+k*600+600]
    ok = t[b'slot']==k and t[b'switch_preset_tactics']==r[537] and t[b'captain']==r[533]
    ok &= [t[b'join_attack'][i] for i in (1,2,3)]==list(r[530:533]) and [t[b'lineup'][i] for i in range(1,41)]==list(r[484:524])
    ok &= [t[b'takers'][i] for i in range(1,7)]==list(r[524:530]) and t[b'raw_hex']==r.hex().encode()
    for p in range(3):
        o=4+160*p; pr=t[b'presets'][p+1]
        for f,ph in enumerate((b'kick_off',b'in_possession',b'out_of_possession')):
            for s in range(11):
                sl=pr[b'formations'][ph][s+1]; fo=o+33*f
                ok &= sl[b'code']==r[fo+s] and sl[b'position']==P[r[fo+s]].encode() and sl[b'y']==r[fo+11+2*s] and sl[b'x']==r[fo+12+2*s]
        ok &= pr[b'sliders'][b'defensive_line']==r[o+142] and pr[b'sliders'][b'compactness']==r[o+143] and pr[b'sliders'][b'support_range']==r[o+140]
        ok &= pr[b'styles'][b'attacking_style'][b'value']==r[o+99] and pr[b'styles'][b'pressuring'][b'value']==r[o+105] and pr[b'fluid_formation']==r[o+156]
        ok &= all(pr[b'instructions'][k2+1][b'id']==r[o+108+8*k2] for k2 in range(4))
    if not ok: bad+=1
    done+=1
t,err=tac(999999)
print("slots decoded",done,"mismatches",bad,"| unknown team ->",err,"| any read outside the table area:",any(not(OFF_TEAMS<=a and a+n<=BASE+nt*600) for a,n in reads))
lv=tac(103)[0]; p1=lv[b'presets'][1]
print("Liverpool (human) slot",lv[b'slot'],"kick-off",[p1[b'formations'][b'kick_off'][i][b'position'].decode() for i in range(1,12)],"line",p1[b'sliders'][b'defensive_line'],"press",p1[b'styles'][b'pressuring'][b'name'].decode(),"join",[lv[b'join_attack'][i] for i in (1,2,3)],"switch",lv[b'switch_preset_tactics'])
