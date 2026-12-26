# Cuts the promo sample from the raw clips in promo/raw (see promo/README.md).
# Run from anywhere: python promo/cut_sample.py
# Needs the imageio-ffmpeg package, which brings its own copy of ffmpeg.
import pathlib, subprocess, tempfile
import imageio_ffmpeg

HERE = pathlib.Path(__file__).resolve().parent
S = (HERE / "raw").as_posix()
OUT = (HERE / "rescue-flight-promo-sample.mp4").as_posix()
CAPS = pathlib.Path(tempfile.mkdtemp()).as_posix()
FF = imageio_ffmpeg.get_ffmpeg_exe()

# Each shot: raw clip, start second, end second, caption under the picture.
shots = [
    ("T", 0.6, 3.2, ""),
    ("D", 2.6, 6.4, "Dispatch has a request"),
    ("D", 17.0, 21.6, "You are the volunteer pilot"),
    ("E", 0.3, 4.0, "Fly through the weather"),
    ("E", 9.0, 12.8, "See it from the cockpit"),
    ("B", 5.4, 9.6, "Pick up an animal who needs a lift"),
    ("I", 0.3, 6.3, "By day or by night"),
    ("G", 11.4, 16.6, "And bring them to someone who is waiting"),
    ("G", 17.3, 20.6, "Earn coins for bigger planes"),
    ("T", 3.2, 6.0, "In development for Roblox"),
]
inputs, parts = [], []
for i, (clip, a, b, text) in enumerate(shots):
    inputs += ["-ss", str(a), "-t", str(round(b - a, 2)), "-i", f"{S}/{clip}.mp4"]
    f = f"[{i}:v]fps=30,scale=1920:980,pad=1920:1080:0:0:color=0x14213d,setsar=1"
    if text:
        tf = f"{CAPS}/cap{i}.txt"
        open(tf, "w", encoding="utf-8").write(text)
        tfe = tf.replace(":", r"\:")
        f += f",drawtext=textfile='{tfe}':fontfile='C\\:/Windows/Fonts/segoeuib.ttf':fontsize=54:fontcolor=white:x=(w-text_w)/2:y=980+(100-text_h)/2-4"
    f += f",format=yuv420p[v{i}]"
    parts.append(f)
n = len(shots)
total = sum(b - a for _, a, b, _ in shots)
parts.append("".join(f"[v{i}]" for i in range(n)) + f"concat=n={n}:v=1:a=0,fade=t=in:st=0:d=0.5,fade=t=out:st={total-0.7:.2f}:d=0.7[out]")
cmd = [FF, "-hide_banner", "-loglevel", "error", "-y", *inputs, "-filter_complex", ";".join(parts), "-map", "[out]", "-an",
       "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-movflags", "+faststart", OUT]
subprocess.run(cmd, check=True)
print("total", total)
