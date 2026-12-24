"""Measure temporal shadow influence independently from rotating PCSS noise."""
from pathlib import Path
import sys
import subprocess
import csv

import numpy as np
from PIL import Image

from compare import ROOT, galleries

COUNT = 318
H, W = 640, 1024


def render(dest, scratch, ffmpeg):
    clips = []
    for i in (1,2):
        src = scratch / f"v{i}.rgb"
        if src.stat().st_size != COUNT*1280*720*3:
            raise ValueError("Unexpected motion length")
        clip = dest / f"v{i}/motion.mp4"
        subprocess.run([ffmpeg,"-loglevel","error","-f","rawvideo","-pixel_format","rgb24",
                        "-video_size","1280x720","-framerate","60","-i",str(src),"-c:v","libx264",
                        "-crf","10","-pix_fmt","yuv420p","-g","15","-movflags","+faststart",str(clip)],check=True)
        clips.extend(["-i",str(clip)])
    subprocess.run([ffmpeg,"-loglevel","error",*clips,"-filter_complex",
                    "[0:v]crop=900:696:190:12[l];[1:v]crop=900:696:190:12[r];[l][r]hstack=inputs=2",
                    "-c:v","libx264","-crf","11","-pix_fmt","yuv420p","-g","15",
                    "-movflags","+faststart",str(dest/"pair.mp4")],check=True)


def analyze(dest, scratch, ffmpeg):
    render(dest,scratch,ffmpeg)
    traj = np.loadtxt(dest/"trajectory.csv",delimiter=",",skiprows=1)
    height = traj[:,4]
    speed = np.abs(np.diff(traj[:,3],prepend=traj[0,3]))*60
    squeeze = int(np.argmin(height[18:84])+18)
    apex = int(np.argmax(traj[84:145,2])+84)
    land = int(np.argmin(height[apex:166])+apex)
    fast = int(np.argmax(speed))
    turn = int(np.argmax(traj[:,3]))
    shots = dict(compress=squeeze, launch=92, apex=apex, impact=land, sprint=fast, turn=turn)
    print("MOTION_POSE",shots,"compression",height[squeeze]/np.median(height[:18]),
          "rise", traj[apex,2]-np.median(traj[:18,2]), "peak speed",speed[fast],flush=True)
    rows = []
    last = np.zeros((H,W),bool)
    older = last.copy()
    previous_change = last.copy()
    debt = np.zeros((H,W),np.uint16)
    for i in range(COUNT):
        a,b = [np.fromfile(scratch/f"v{v}-{i}.bin","<u4").reshape(H,W) for v in (1,2)]
        gel = (b & 65536) != 0
        mismatch = np.count_nonzero((a^b) & 65536)
        diff_depth = np.count_nonzero(((a^b)>>17)[gel])
        current = ((b>>8)&255).astype(np.int16)
        after = (b&255).astype(np.int16)
        change = np.abs(after-current)
        valid = (b!=0) & (a!=0)
        reveal = last & ~gel & valid
        behind = older & ~last & ~gel & valid
        new = gel & ~last
        carry = behind & previous_change & (change>=13)
        previous_change = change>=13
        debt = np.where((change>=13)&valid, debt+1, 0)
        line = dict(frame=i,gel_pixels=int(gel.sum()),mask_mismatch=mismatch,
                    depth_mismatch=diff_depth,active=int(valid.sum()),max_streak=int(debt[gel].max(initial=0)),
                    repeated_reveal=int(carry.sum()),uncovered=int((last & ~gel).sum()),
                    raw_error=int(((a&255)!=((a>>8)&255)).sum()))
        for name,mask in (("skin",gel),("new",new),("reveal",reveal),("behind",behind)):
            values=change[mask]
            line[name+"_n"]=values.size
            line[name+"_sum"]=int(values.sum())
            line[name+"_peak"]=int(values.max(initial=0))
            line[name+"_gt5"]=int((values>=13).sum())
            line[name+"_black"]=int(((current[mask]==0)&(after[mask]>=3)).sum())
        rows.append(line)
        older,last = last,gel
    with (dest/"history.csv").open("w",newline="") as f:
        writer = csv.DictWriter(f,fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
    print("MOTION_MASK",min(r["gel_pixels"] for r in rows),max(r["gel_pixels"] for r in rows),
          "mismatch",sum(r["mask_mismatch"] for r in rows),"depth",sum(r["depth_mismatch"] for r in rows),flush=True)
    for label,start,end in (("hold",0,18),("charge",18,84),("jump",84,135),("land",135,180),("run",180,246),("turn",246,318)):
        print("MOTION_METRIC",label,[(k,sum(r[k+"_n"] for r in rows[start:end]),
              sum(r[k+"_gt5"] for r in rows[start:end]),max(r[k+"_peak"] for r in rows[start:end]))
              for k in ("skin","new","reveal","behind")],flush=True)
    shots["reveal"]=max(range(1,COUNT), key=lambda i: rows[i]["reveal_gt5"]*10000+rows[i]["reveal_n"])
    shots["influence"]=max(range(84,COUNT), key=lambda i: rows[i]["skin_gt5"])
    print("MOTION_SELECTED",shots,flush=True)
    strip = Image.new("RGB",(960,4*346))
    panels = ["compress","apex","impact","sprint"]
    for v in (1,2):
        rgb=np.memmap(scratch/f"v{v}.rgb",dtype=np.uint8,mode="r",shape=(COUNT,720,1280,3))
        for label,idx in shots.items():
            frame = Image.fromarray(rgb[idx])
            frame.save(dest/f"v{v}/{label}.png")
            if label in panels:
                x,y=np.rint(traj[idx,6:8]).astype(int)
                left,top=max(0,min(x-240,800)),max(0,min(y-173,374))
                strip.paste(frame.crop((left,top,left+480,top+346)),((v-1)*480,panels.index(label)*346))
    strip.save(dest/"compare.png")
    groups=galleries(ROOT,lambda p:[str(p)] if p.is_file() else None,
                     lambda p,r:p.resolve().is_relative_to(r),group_id="review-自定义对比",subject_id=dest.name)
    versions=groups[0]["parts"][0]["versions"]
    if len(versions)!=2 or any(not v["video"] or len(v["views"])!=len(shots) for v in versions):
        raise ValueError("Motion gallery incomplete")
    if min(r["gel_pixels"] for r in rows)==0 or np.any(np.diff(traj[:,0])!=1):
        raise ValueError("Missing gel or frames")
    if any(r["mask_mismatch"] or r["depth_mismatch"] or r["raw_error"] for r in rows):
        raise ValueError("Views or single-frame control did not match")
    if not any(r["skin_sum"] for r in rows):
        raise ValueError("Temporal influence was never observed")
    if height[squeeze] >= np.median(height[:18])*0.85 or traj[apex,2]-traj[0,2] <= 0.35 or speed[fast]<2:
        raise ValueError("Insufficient motion")


if __name__=="__main__":
    analyze(Path(sys.argv[1]).resolve(),Path(sys.argv[2]),sys.argv[3])
