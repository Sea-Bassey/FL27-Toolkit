# Automatic tactics for every club of the agreed leagues that has no hand-made spec (Tactics chat, 2026-11-24).
# Shape family from the club's own stock kick-off formation (world Tactics database), style tier from squad strength
# rank inside its league, per-club seeded choice and mirroring for variety. Researched overrides (OV) win.
O433h=sh(('CB',62,14),('CB',42,14),('RB',88,15),('LB',16,15),('CMF',64,28),('DMF',52,23),('CMF',40,28),('RWF',86,37),('LWF',18,37),('CF',52,42))
def mirror(s): return [GK]+[(L.FLIP.get(p,p),104-x,y) for p,x,y in s[1:]]
FAMS={
 'B4A':([K_A,K_B,K_C],{'top':[I325V,I3241,I235,I325N,I244],'mid':[I325T,I4231a,I244s,I4231f,I244b,I235u],'low':[I424,I424p,I4231w,I4231a]},{'top':[O442h,Opress],'mid':[O442m,O4411],'low':[O4411,O442m]}),
 'B433':([K433],{'top':[I433,I235,I235u],'mid':[I433,I235u],'low':[I433]},{'top':[O433h],'mid':[O4141,O433h],'low':[O4141]}),
 'B442':([K442],{'top':[I442c,I442b],'mid':[I442a,I442d,I442b],'low':[I442d,I442a]},{'top':[O442fh],'mid':[O442f],'low':[O442fl]}),
 'B3421':([K3421],{'top':[ICHE,IFOR],'mid':[IFOR,ICHE],'low':[IFOR]},{'top':[O523],'mid':[O541,O523],'low':[O541]}),
 'B352':([K352],{'top':[IELC,ILEE],'mid':[ILEE,IELC],'low':[IGET,ILEE]},{'top':[O532],'mid':[O532],'low':[O532]}),
 'B343':([K343],{'top':[ICEL],'mid':[ICEL],'low':[ICEL]},{'top':[OCEL],'mid':[OCEL],'low':[OCEL]}),
 'B541':([K541],{'top':[IHUL],'mid':[IHUL],'low':[IHUL]},{'top':[OHUL],'mid':[OHUL],'low':[OHUL]}),
}
# league key in CompetitionEntry (byte 8, flag byte 11, u16 at 6) -> label
LEAGUES={(10,0,0):'Serie A',(39,0,0):'Bundesliga',(12,0,0):'Ligue 1',(14,0,0):'Liga Portugal',(13,0,0):'Eredivisie',(111,0,0):'Belgian Pro League',
 (119,0,0):'Super Lig',(66,0,0):'Championship',(21,0,0):'Brasileirao',(22,0,0):'Argentina Primera',(40,0,0):'MLS',(212,0,6185):'Liga MX',
 (139,0,0):'Saudi Pro League',(137,0,0):'Scottish Premiership',(67,0,0):'La Liga 2',(69,0,0):'Serie B',(19,1,6185):'2. Bundesliga',(68,0,0):'Ligue 2',
 (245,0,6185):'Austrian Bundesliga',(239,0,6185):'Swiss Super League',(128,0,0):'Danish Superliga',(117,0,0):'Greek Super League'}
# researched overrides: league -> {name substring: (family, tier, {style overrides}, mirrored)}  sources: starting11.com club pages 11-24, research report 11-23
OV={
 'Serie A':{'Atalanta':('B433','top',{},0),'Bologna':('B3421','mid',{},0),'Cagliari':('B352','low',{},0),'Como':('B4A','top',{},0),'Fiorentina':('B352','mid',{},0),
   'Frosinone':('B433','mid',{'atk':'counter'},0),'Genoa':('B3421','mid',{},1),'Juventus':('B3421','top',{},0),'Lazio':('B433','mid',{'press':'aggr','dl':7},0),
   'Lecce':('B4A','low',{},0),'Inter':('B352','top',{'dl':7},0),'AC Milan':('B3421','top',{},1),'Monza':('B3421','low',{'press':'aggr','dl':7,'defs':'front','cp':7,'nd':2,'di':['gegen']},0),
   'Napoli':('B433','mid',{'atk':'counter','dl':4},0),'Parma':('B352','low',{},1),'Roma':('B3421','top',{'dl':7},0),'Sassuolo':('B343','low',{},0),'Torino':('B352','mid',{},0),
   'Udinese':('B3421','low',{},1),'Venezia':('B352','low',{},0)},
 'Bundesliga':{'Bayern':('B4A','top',{'dl':9},0),'Dortmund':('B3421','top',{'press':'cons','dl':6},0),'Leipzig':('B433','top',{'atk':'counter'},0),'Leverkusen':('B4A','top',{},1),
   'Eintracht':('B442','mid',{'atk':'counter'},0),'Stuttgart':('B4A','top',{},0),'Werder':('B4A','mid',{'atk':'counter'},1),'Mainz':('B352','mid',{'press':'aggr','dl':7},0),
   'Union':('B442','mid',{'press':'aggr','dl':7,'atk':'counter'},0),'gladbach':('B442','mid',{'press':'aggr','dl':7},1),'Hamburg':('B3421','mid',{},0)},
 'Ligue 1':{'Paris Saint':('B433','top',{'dl':9},0),'Lyon':('B433','top',{},1),'Strasbourg':('B4A','mid',{},0),'Lens':('B343','mid',{},0),'Le Havre':('B352','low',{},0),
   'Marseille':('B4A','top',{},1),'Monaco':('B4A','top',{},0),'Lille':('B4A','top',{},1)},
}
AUTO={}
def auto_fill():
    import random as _r
    ce=zlib.decompress(open(WPES+r"\CompetitionEntry.bin",'rb').read()[16:])
    mem=collections.defaultdict(list)
    for k in range(len(ce)//12):
        r=struct.unpack_from('<IHHBBBB',ce,k*12); mem[(r[3],r[6],r[2])].append(r[0])
    tf=zlib.decompress(open(WPES+r"\TacticsFormation.bin",'rb').read()[16:]); tc=zlib.decompress(open(WPES+r"\Tactics.bin",'rb').read()[16:])
    p0={}
    for i in range(len(tc)//12):
        tid,team,v=struct.unpack_from('<III',tc,i*12)
        if (v>>24)&1==0: p0[tid]=team
    ko0=collections.defaultdict(dict)
    for i in range(len(tf)//12):
        tid,pos,y,x,fs=struct.unpack_from('<IB3xBBBx',tf,i*12)
        if fs>>4==0 and tid in p0: ko0[p0[tid]][fs&15]=POS[pos]
    pa=zlib.decompress(open(OPES+r"\PlayerAssignment.bin",'rb').read()[16:]); sq=collections.defaultdict(list)
    for i in range(len(pa)//16):
        e,pid,team,hh,f1,f2=struct.unpack_from('<IIIHBB',pa,i*16)
        if pid in PLY: sq[team].append(PLY[pid]['ovr'])
    def strength(t): v=sorted(sq.get(t,[]),reverse=True)[:11]; return sum(v)/len(v) if v else 0
    def family(t):
        r=[ko0[t].get(s,'') for s in range(11)]; cb=r.count('CB'); cf=r.count('CF')
        if cb>=3:
            if cf>=2: return 'B352'
            if 'RWF' in r or 'LWF' in r: return 'B343'
            if 'RB' in r or 'LB' in r: return 'B541'
            return 'B3421'
        if cf>=2: return 'B442'
        return 'B4A' if 'AMF' in r else 'B433'
    for lk,lname in LEAGUES.items():
        teams=[t for t in mem.get(lk,[]) if t not in CLUBS]
        if not 10<=len(mem.get(lk,[]))<=30: die("league %s has %d clubs"%(lname,len(mem.get(lk,[]))))
        rank=sorted(mem[lk],key=lambda t:-strength(t)); n=len(rank)
        for t in teams:
            rng=_r.Random(t*104729); nm=TEAM.get(t,'')
            ov=next((v for k,v in OV.get(lname,{}).items() if k in nm),None)
            pos=rank.index(t); tier='top' if pos<max(3,n//4) else 'low' if pos>=n-max(4,(n*35)//100) else 'mid'
            fam=family(t); mir=rng.random()<0.5; extra={}
            if ov: fam,tier,extra,mir=ov[0],ov[1],ov[2],bool(ov[3])
            kos,ips,oops=FAMS[fam]; cands=[]
            for ko in kos:
                for ip in ips[tier]:
                    for oop in oops[tier]:
                        if ok_shape(ip,ko) and ok_shape(oop,ko): cands.append((ko,ip,oop))
            if not cands: die("no valid shape set for %s %s"%(nm,fam))
            ko,ip,oop=cands[rng.randrange(len(cands))]
            if mir: ko,ip,oop=mirror(ko),mirror(ip),mirror(oop)
            b3=fam not in('B4A','B433','B442')
            if tier=='top':
                st=dict(atk='poss',build='short',zone=rng.choice(['wide','center']),posn='flex',defs='front',contain='middle',press='aggr',sr=5,na=2,dl=rng.choice([7,8]),cp=6,nd=2,
                        ai=['hug'] if b3 else [rng.choice(['ffb','afb']),'tiki'],di=['gegen'])
            elif tier=='mid':
                poss=rng.random()<0.5
                st=dict(atk='poss' if poss else 'counter',build='short' if poss or rng.random()<0.5 else 'long',zone=rng.choice(['wide','center']),posn='flex' if poss else 'maintain',
                        defs='front',contain=rng.choice(['middle','wide']),press='cons',sr=6,na=2,dl=rng.choice([5,6]),cp=rng.choice([7,8]),nd=2,
                        ai=[rng.choice(['wingrot','afb','hug'])] if not b3 else ['hug'],di=['swarm'])
            else:
                dl=rng.choice([4,5]); ao=dl<=4
                st=dict(atk='counter',build='long',zone='wide',posn='maintain',defs='allout' if ao else 'front',contain='middle',press='cons',sr=7,na=2,dl=dl,cp=9 if ao else 8,nd=3 if ao else 2,
                        ai=['cross'],di=['deep','swarm'] if ao else ['swarm'])
            st.update(extra)
            if st['press']=='aggr' and st['dl']<7: st['dl']=7
            if st['dl']<=4: st.update(defs='allout',cp=max(st['cp'],9))
            CLUBS[t]=(('B3' if b3 else 'B4'),ko,ip,oop,dict(fbw=False,**st),['']*11,None)
            AUTO[t]=(lname,fam,tier,'researched' if ov else 'archetype')
    rows=["%s | %s | %s | %s | %s"%(v[0],TEAM.get(t,t),v[1],v[2],v[3]) for t,v in sorted(AUTO.items(),key=lambda kv:(kv[1][0],kv[1][2],TEAM.get(kv[0],'')))]
    open(OUT+r"\auto_clubs.txt",'w',encoding='utf-8').write("\n".join(rows)); print("auto clubs:",len(AUTO))
