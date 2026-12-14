import sys,io,json
src=open(r"C:\Games\FL27_staging\tactics_20261123\scripts\build_batch1.py",encoding='utf-8-sig').read()
sys.stdout.reconfigure(encoding='utf-8'); _so=sys.stdout; src=src.replace("sys.stdout.reconfigure(encoding='utf-8')","pass"); sys.stdout=io.StringIO(); exec(src); sys.stdout=_so
want=['Arsenal','Liverpool','Manchester City','Newcastle','Chelsea','Hull']
out=[]
for tid,(key,ps,xi,ja,roster) in built.items():
    if key in want:
        out.append(dict(n=key,p=[PLY[roster[i]]['name'].split()[-1] for i in xi],j=[PLY[roster[i]]['name'].split()[-1] for i in ja],
            s=[[q[3][k] for k in ('atk','build','press','posn','dl','cp')] for q in ps],
            f=[[["%s,%d,%d"%r for r in ph] for ph in q[:3]] for q in ps]))
print(json.dumps(out,ensure_ascii=True,separators=(',',':')))
