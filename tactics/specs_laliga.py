# La Liga 2026/27 (batch 2). Source for formations and usual XIs: starting11.com club pages read 2026-11-24, plus the batch 1 research report.
K442=sh(('CB',64,10),('CB',40,10),('RB',90,13),('LB',14,13),('CMF',60,23),('DMF',44,20),('CF',62,43),('RMF',88,27),('LMF',16,27),('CF',42,44))
I442a=sh(('CB',60,11),('CB',36,11),('RB',84,13),('LMF',10,28),('CMF',60,26),('DMF',46,20),('CF',60,45),('RWF',92,38),('AMF',36,32),('CF',44,45))
I442b=sh(('CB',64,11),('CB',40,11),('RMF',92,24),('LMF',12,24),('CMF',60,24),('DMF',46,19),('CF',60,45),('AMF',68,32),('AMF',36,32),('CF',44,45))
I442c=sh(('CB',62,11),('CB',42,11),('RB',90,15),('LB',14,15),('CMF',60,25),('DMF',46,20),('SS',58,38),('RWF',94,39),('LWF',10,39),('CF',46,45))
I442d=sh(('CB',62,11),('CB',40,11),('RB',90,14),('LMF',12,25),('CMF',60,24),('DMF',46,20),('CF',60,44),('RMF',90,30),('AMF',34,31),('CF',44,45))
O442f=sh(('CB',62,10),('CB',42,10),('RB',88,12),('LB',16,12),('CMF',60,22),('DMF',44,20),('CF',58,40),('RMF',88,24),('LMF',16,24),('CF',46,41))
O442fl=sh(('CB',62,8),('CB',42,8),('RB',88,10),('LB',16,10),('CMF',60,19),('DMF',44,17),('CF',58,40),('RMF',88,20),('LMF',16,20),('CF',46,41))
O442fh=sh(('CB',62,13),('CB',42,13),('RB',88,15),('LB',16,15),('CMF',60,26),('DMF',44,24),('CF',58,41),('RMF',88,30),('LMF',16,30),('CF',46,42))
K433=sh(('CB',64,10),('CB',40,10),('RB',90,13),('LB',14,13),('CMF',64,26),('DMF',52,19),('CMF',40,26),('RWF',90,38),('LWF',14,38),('CF',52,44))
I433=sh(('CB',64,11),('CB',40,11),('RB',90,15),('LB',14,15),('AMF',66,32),('DMF',52,20),('AMF',38,32),('RWF',94,40),('LWF',10,40),('CF',52,45))
O4141=sh(('CB',62,10),('CB',42,10),('RB',88,12),('LB',16,12),('CMF',64,24),('DMF',52,18),('CMF',40,24),('RMF',88,25),('LMF',16,25),('CF',52,40))
IBAR=sh(('CB',62,13),('CB',38,13),('RB',84,15),('LMF',8,30),('DMF',58,22),('DMF',44,23),('AMF',56,34),('RWF',96,42),('SS',32,41),('CF',52,46))
OBAR=sh(('CB',62,15),('CB',42,15),('RB',88,15),('LB',16,15),('DMF',60,25),('DMF',44,25),('SS',58,40),('RMF',88,31),('LMF',16,31),('CF',46,42))
IGET=sh(('CB',72,10),('CB',52,9),('CB',32,10),('RMF',92,27),('LMF',12,27),('DMF',52,19),('CMF',64,28),('CMF',40,28),('CF',60,46),('SS',44,39))
IELC=sh(('CB',76,12),('CB',52,10),('CB',28,12),('RMF',95,32),('LMF',9,32),('DMF',52,21),('AMF',64,33),('CMF',40,28),('CF',60,46),('SS',42,40))
K343=sh(('CB',72,10),('CB',52,9),('CB',32,10),('RMF',92,25),('LMF',12,25),('DMF',60,20),('DMF',44,20),('RWF',86,38),('LWF',18,38),('CF',52,44))
ICEL=sh(('CB',74,12),('CB',52,10),('CB',30,12),('RMF',95,31),('LMF',9,31),('DMF',60,21),('DMF',44,21),('SS',68,39),('SS',36,39),('CF',52,46))
OCEL=sh(('CB',70,10),('CB',52,9),('CB',34,10),('RB',90,13),('LB',14,13),('DMF',60,20),('DMF',44,20),('RMF',86,24),('LMF',18,24),('CF',52,40))
E=['']*11
def g(n): return [n]+['']*10
CLUBS.update({
 108:('B4',K_A,IBAR,OBAR,S('poss','short','wide','flex','front','middle','aggr',4,3,10,5,2,['tiki','afb'],['gegen']),['joan garc','cubars','martin','cancelo','','rodri','pedri','fermin','yamal','gordon','raphinha'],None),
 109:('B4',K_A,mirror4(I325T),O4411,S('counter','short','center','maintain','front','middle','cons',6,2,5,8,2,['afb'],['swarm']),['courtois','konate','huijsen','dumfries','cucurella','valverde','','bellingham','guler','vinicius','mbappe'],None),
 172:('B4',K442,I442a,O442f,S('counter','short','center','maintain','allout','middle','cons',6,2,4,9,3,['afb'],['swarm','deep']),['oblak','','hancko','llorente','grimaldo','barrios','hjulmand','','simeone','baena',''],None),
 194:('B4',K_A,I4231a,O442m,S('poss','short','wide','flex','front','middle','cons',5,2,6,7,2,['tiki','afb'],['swarm']),['valles','bartra','natan','bellerin','','roca','','isco','antony','ezzalzouli',''],None),
 195:('B3',K343,ICEL,OCEL,S('poss','short','wide','flex','front','wide','cons',5,2,6,7,2,['wingrot'],['swarm']),['radu','','lago','','','','moriba','','','','jutgla'],None),
 196:('B4',K442,I442b,O442f,S('poss','short','center','flex','front','middle','cons',5,2,6,7,2,['afb'],['swarm']),['remiro','zubeldia','','aramburu','gomez','sucic','','oyarzabal','guedes','barrenetxea',''],None),
 258:('B4',K_A,I244b,Opress,S('counter','short','wide','flex','front','middle','aggr',6,2,7,7,2,['afb'],['gegen']),['simon','yeray','laporte','areso','yuri','','galarreta','sancet','williams','',''],None),
 259:('B4',K_A,I325T,O4411,S('counter','short','wide','maintain','front','middle','cons',6,2,5,8,2,['wingrot'],['swarm']),['dmitrovic','','cabrera','el hilali','','exposito','','','dolan','','roberto fern'],None),
 260:('B4',mirror4(K442),mirror4(I442a),O442fl,S('counter','long','wide','maintain','allout','middle','cons',7,2,4,9,3,['cross'],['deep','swarm']),g('herrero'),None),
 263:('B4',K_A,I424,O4411,S('counter','long','wide','maintain','front','wide','cons',7,2,5,8,2,['cross','hug'],['swarm']),['herrera','catena','boyomo','','bretones','moncayola','','moi gomez','ruben garc','','budimir'],None),
 264:('B4',K_A,I244s,O442m,S('poss','short','center','flex','front','middle','cons',5,2,6,7,2,['afb'],['swarm']),E,None),
 265:('B4',K_A,I424p,O4411,S('counter','long','wide','maintain','front','middle','cons',6,2,5,8,2,['cross'],['swarm']),['vlachodimos','','salas','','suazo','agoume','','','','',''],None),
 267:('B4',K442,I442c,O442fh,S('poss','short','wide','flex','front','middle','aggr',5,2,7,7,2,['hug'],['gegen']),['','mourino','veiga','','cardona','comesana','gueye','mikautadze','pepe','moleiro',''],None),
 110:('B4',K442,I442d,O442fl,S('counter','long','wide','maintain','allout','middle','cons',7,2,4,9,3,['cross'],['deep','swarm']),['dimitrievski','tarrega','','maffeo','gaya','guerra','pepelu','duro','','','danjuma'],None),
 111:('B4',mirror4(K442),mirror4(I442d),O442f,S('counter','long','wide','maintain','front','middle','cons',6,2,5,8,2,['cross'],['swarm']),E,None),
 361:('B3',K352,IELC,O532,S('poss','short','center','flex','front','middle','cons',5,2,6,7,2,['tiki'],['swarm']),g('dituro'),None),
 362:('B3',K352,IGET,O532,S('counter','long','center','maintain','allout','middle','cons',7,1,3,10,3,['cross'],['deep','swarm']),g('soria'),None),
 366:('B4',K433,I433,O4141,S('counter','short','wide','maintain','front','middle','cons',6,2,5,8,2,['hug'],['swarm']),g('ryan'),None),
 370:('B4',K_C,I235,O442h,S('counter','short','wide','flex','front','middle','aggr',6,2,7,7,2,['afb'],['gegen']),g('audero'),None),
 4145:('B3',K352,ILEE,O532,S('counter','long','center','maintain','allout','middle','cons',6,2,4,9,3,['cross'],['deep','swarm']),g('sivera'),None),
})
