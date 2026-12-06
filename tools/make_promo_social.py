#!/usr/bin/env python3
"""Social cuts of the 0.3.0 promo: Instagram Reels (~20 s) and TikTok (~15 s).

Input: the effects-only take of the real game,
  LEGEND_PROMO_SFX_ONLY=1 scripts/record_promo.sh <work>
(Movie Maker, 1080x1920, 30 fps, music bus muted, the no-ads provider: no ad
can appear). Every shot is a cut of that recording, full frame, no captions.
Gameplay shots are sped up in the edit (1.5-2x, the game itself is not
faster); the awakening plays at normal speed. Sound: the game's own effects
only, no music, levelled to about -14 LUFS. The only added element is the
end card: the app icon, "Legend Arrow" and "Get it on Google Play" on the
game's own off-white.

  python3 tools/make_promo_social.py <work_dir> <out_dir>
Writes <out>/legend_arrow_instagram.mp4 and <out>/legend_arrow_tiktok.mp4
(H.264 High, yuv420p, 1080x1920, 30 fps, AAC 48 kHz) and fails if a length,
size or frame rate is off.
"""
import json
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_promo_video as base  # noqa: E402

FPS = base.FPS
W, H = 1080, 1920


def cuts(m):
    """name -> ([(start_frame, end_frame, speed, kind)], min_s, max_s).
    Frames index the take; kind footage|end. Speed 1.0 = real time."""
    hook = m["hook_start"]                 # Starwing Dragon awakening (World 10)
    rp, rr = m["replay_start"], m["results_record"]
    w05, w10 = m["hard_w05"], m["hard_w10"]
    clears = (rp + 15, rp + 93, 2.0, "footage")         # World 1 board emptied, first tap at once
    stars = (rr + 4, rr + 49, 1.0, "footage")           # 3 stars, "New record!"
    awaken = (hook + 4, hook + 140, 1.0, "footage")     # arrows gather, the dragon appears (Continue shows at +144)
    return {
        "instagram": ([
            clears,
            stars,
            (w05 + 180, w05 + 390, 2.0, "footage"),         # World 5 board nearly emptied
            (w10 + 220, w10 + 390, 2.0, "footage"),         # World 10, the densest board
            awaken,
            (m["bestiary_many"], m["bestiary_many_end"], 1.3, "footage"),  # bestiary scrolling
            (hook + 64, hook + 148, 1.0, "end"),
        ], 18.0, 22.0),
        "tiktok": ([
            clears,
            (rr + 4, rr + 34, 1.0, "footage"),
            (w10 + 130, w10 + 390, 2.0, "footage"),
            awaken,
            (hook + 58, hook + 148, 1.0, "end"),
        ], 13.0, 16.0),
    }


def vfilter(kind, dur, sp):
    pts = f"setpts=(PTS-STARTPTS)/{sp}"
    if kind == "footage":
        return f"[0:v]{pts},scale={W}:{H},format=yuv420p[v]"
    font = base.esc(base.FONT)
    # Rounded app icon (radius 76 of 400), as launchers show it.
    r = 76
    corner = (f"if(gt(abs(W/2-X),W/2-{r})*gt(abs(H/2-Y),H/2-{r}),"
              f"if(lte(hypot({r}-(W/2-abs(W/2-X)),{r}-(H/2-abs(H/2-Y))),{r}),255,0),255)")
    return ";".join([
        # Background: the game's own off-white with a soft vignette (no footage
        # shows through, so no screen text can).
        f"[0:v]{pts},scale={W}:{H},drawbox=x=0:y=0:w=iw:h=ih:color=0xF7F6F2:t=fill,"
        f"vignette=angle=PI/12[bg]",
        f"[1:v]scale=400:400,format=rgba,geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='{corner}'[ic]",
        "[bg][ic]overlay=(W-w)/2:560[b0]",
        f"[b0]drawtext=fontfile='{font}':text='Legend Arrow':fontsize=128:fontcolor={base.INK}"
        ":x=(w-tw)/2:y=1030,"
        f"drawtext=fontfile='{font}':text='Get it on Google Play':fontsize=60:fontcolor=white"
        f":box=1:boxcolor={base.ACCENT}:boxborderw=30:x=(w-tw)/2:y=1250,"
        f"fade=t=in:st=0:d=0.2:color=0xF7F6F2,format=yuv420p[v]",
    ])


def render(i, seg, work, tmp):
    a, b, sp, kind = seg
    src = (b - a) / FPS
    dur = src / sp
    out = os.path.join(tmp, f"s{i:02d}.mkv")
    tempo = f"atempo={sp}," if sp != 1.0 else ""
    fo = dur if kind == "end" else 0.015   # end card: effects fade out under it
    af = f"{tempo}afade=t=in:st=0:d=0.015,afade=t=out:st={dur - fo:.3f}:d={fo:.3f}"
    subprocess.run(["ffmpeg", "-v", "error", "-y",
                    "-ss", f"{a / FPS:.4f}", "-t", f"{src:.4f}", "-i", os.path.join(work, "promo.avi"),
                    "-loop", "1", "-t", f"{dur:.4f}", "-i", base.ICON,
                    "-filter_complex", vfilter(kind, dur, sp), "-map", "[v]", "-map", "0:a", "-af", af,
                    "-r", str(FPS), "-t", f"{dur:.4f}", "-c:v", "libx264", "-crf", "12", "-preset", "medium",
                    "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2", out], check=True)
    return out, dur


def probe(path):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_streams", "-show_format", "-of", "json", path],
                       check=True, capture_output=True, text=True)
    return json.loads(r.stdout)


def main():
    work, out_dir = sys.argv[1], sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    m = base.marks(work)
    for name, (segs, lo, hi) in cuts(m).items():
        with tempfile.TemporaryDirectory() as tmp:
            parts = [render(i, s, work, tmp) for i, s in enumerate(segs)]
            total = sum(d for _, d in parts)
            print(f"make_promo_social: {name}: {len(parts)} shots, {total:.2f} s")
            if not lo <= total <= hi:
                sys.exit(f"make_promo_social: {name} is {total:.2f} s, expected {lo}-{hi} s")
            lst = os.path.join(tmp, "list.txt")
            with open(lst, "w") as f:
                f.writelines(f"file '{p}'\n" for p, _ in parts)
            dst = os.path.join(out_dir, f"legend_arrow_{name}.mp4")
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", lst,
                            "-af", "highpass=f=60,acompressor=threshold=-24dB:ratio=3:attack=2:release=80,"
                                   "loudnorm=I=-14:TP=-1.5:LRA=9",
                            "-c:v", "libx264", "-profile:v", "high", "-level", "4.2", "-crf", "14",
                            "-preset", "slow", "-maxrate", "16M", "-bufsize", "32M",
                            "-pix_fmt", "yuv420p", "-r", str(FPS),
                            "-c:a", "aac", "-b:a", "192k", "-ar", "48000",
                            "-t", f"{total:.3f}", "-movflags", "+faststart", dst], check=True)
        info = probe(dst)
        v = next(s for s in info["streams"] if s["codec_type"] == "video")
        ok = (v["codec_name"] == "h264" and (v["width"], v["height"]) == (W, H)
              and v["r_frame_rate"] == f"{FPS}/1" and v["pix_fmt"] == "yuv420p"
              and lo <= float(info["format"]["duration"]) <= hi + 0.1)
        print(f"make_promo_social: {dst} {os.path.getsize(dst)} bytes, "
              f"{float(info['format']['duration']):.2f} s, {int(info['format']['bit_rate']) // 1000} kb/s")
        if not ok:
            sys.exit(f"make_promo_social: {dst} does not match 1080x1920 H.264 30 fps yuv420p")


if __name__ == "__main__":
    main()
