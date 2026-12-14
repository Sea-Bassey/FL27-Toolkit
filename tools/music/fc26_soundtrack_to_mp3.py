import mmap, struct, subprocess, os, sys, imageio_ffmpeg
FF=imageio_ffmpeg.get_ffmpeg_exe(); O=r"C:\Games\FL27_staging\music_fc26"
p=r"C:\Games\SP Football Life 2027\download\SMK_Addmusic.cpk"
f=open(p,'rb'); m=mmap.mmap(f.fileno(),0,access=mmap.ACCESS_READ); base=0x3a00
n=struct.unpack_from('<I',m,base+8)[0]; align=struct.unpack_from('<H',m,base+12)[0]; offs=base+16+n*2
o=[struct.unpack_from('<I',m,offs+i*4)[0] for i in range(n+1)]
log=open(O+r"\convert.log",'a',encoding='utf-8')
log.write(f"files {n} ffmpeg {FF}\n"); log.flush()
for i in range(n):
    out=O+rf"\mp3\fc26_{i+1:03d}.mp3"
    if os.path.exists(out) and os.path.getsize(out)>100000: continue
    s=base+(o[i]+align-1)//align*align; e=base+o[i+1]; tmp=O+r"\tmp.adx"
    open(tmp,'wb').write(m[s:e])
    hdr=m[s:s+0x20]
    r=subprocess.run([FF,'-y','-loglevel','error','-i',tmp,'-b:a','192k',out],capture_output=True,text=True)
    log.write(f"{i+1} size {e-s} enc_flag {hdr[0x13]} rate {struct.unpack('>I',hdr[8:12])[0]} ch {hdr[7]} rc {r.returncode} {r.stderr.strip()[:150]}\n"); log.flush()
log.write("DONE\n"); log.close()
