# Cuts the narrated promo: gameplay shots timed to a voice take, with a music bed.
# Run: python promo/cut_narrated.py 1     (or 2, for the other voice take)
# Needs the raw clips in promo/raw and the audio in promo/raw/audio (see promo/README.md),
# and the imageio-ffmpeg package, which brings its own copy of ffmpeg.
import pathlib, subprocess, sys, tempfile
import imageio_ffmpeg

TAKE = int(sys.argv[1]) if len(sys.argv) > 1 else 1
HERE = pathlib.Path(__file__).resolve().parent
RAW = (HERE / "raw").as_posix()
OUT = (HERE / f"rescue-flight-promo-narrated-take{TAKE}.mp4").as_posix()
TMP = pathlib.Path(tempfile.mkdtemp()).as_posix()
FF = imageio_ffmpeg.get_ffmpeg_exe()

LEAD = 1.0   # seconds of picture and music before the voice starts
GAP = 0.7    # silence added between paragraphs so the read can breathe
TAIL = 4.4   # seconds of picture and music after the voice ends

# The approved script, one caption card per line, with each card's start and end
# second in the voice take (from the generator's word timings). `None` marks a
# paragraph break; the number after it is where that take is cut to add the gap.
LINES = [
    "This is Rescue Flight.",
    "It's a game I'm building on Roblox.",
    "It's based on the real rescue flying I do.",
    None,
    "You're a volunteer pilot.",
    "Dispatch sends you a request,",
    "and there's an animal out there that needs a lift.",
    None,
    "So you take off,",
    "and you fly it.",
    "Sometimes through weather.",
    "Sometimes at night.",
    None,
    "You pick them up,",
    "you keep the flight smooth,",
    "and you bring them to somebody who's waiting.",
    None,
    "It's still in the works.",
    "Follow along and see how it goes.",
]
TIMES = {
    1: [(0.08, 1.40), (1.60, 3.60), (3.64, 5.92), 6.16,
        (6.40, 7.92), (8.16, 9.52), (9.64, 11.92), 12.12,
        (12.32, 13.36), (13.40, 14.40), (14.48, 15.84), (16.04, 17.20), 17.24,
        (17.28, 18.16), (18.24, 19.52), (19.56, 21.68), 21.72,
        (21.76, 23.04), (23.16, 24.72)],
    2: [(0.08, 1.60), (1.64, 3.60), (3.64, 6.08), 6.26,
        (6.45, 8.00), (8.20, 9.60), (9.76, 12.24), 12.28,
        (12.32, 13.31), (13.33, 14.32), (14.52, 15.81), (15.95, 17.12), 17.16,
        (17.20, 18.13), (18.19, 19.55), (19.57, 21.68), 21.72,
        (21.76, 23.12), (23.20, 24.72)],
}[TAKE]

# Cards in video time, and where the voice take is cut.
cards, cuts = [], []
for text, t in zip(LINES, TIMES):
    if text is None:
        cuts.append(t)
    else:
        shift = LEAD + GAP * len(cuts)
        cards.append((text, t[0] + shift, t[1] + shift))
voice_end = cards[-1][2]
total = round(voice_end + TAIL, 2)

# Shots: raw clip, the second in it where the shot starts, and the card it begins on
# (with a small lead so the cut lands just before the words).
SHOTS = [
    ("T", 0.4, None, 0.0),    # title screen
    ("D", 22.0, 1, 0.10),     # climbing out over the coast
    ("E", 9.0, 2, 0.05),      # the cockpit
    ("D", 2.6, 3, 0.35),      # the request board
    ("B", 5.4, 5, 0.05),      # a beagle waiting by the runway
    ("D", 18.6, 6, 0.35),     # take-off
    ("E", 0.3, 8, 0.05),      # in a storm
    ("I", 2.2, 9, 0.10),      # night landing
    ("I", 13.75, 10, 0.35),    # a dog hops aboard
    ("F", 16.5, 11, 0.05),    # flying with an animal aboard
    ("G", 12.0, 12, 0.05),    # the hand-over
    ("G", 17.6, 13, 0.30),    # coins
    ("T", 0.4, 14, 0.00),     # title screen again
]
starts = [0.0 if card is None else round(cards[card][1] - lead, 2) for _, _, card, lead in SHOTS]
ends = starts[1:] + [total]

inputs, parts = [], []
for i, (clip, src, _, _) in enumerate(SHOTS):
    length = round(ends[i] - starts[i], 2)
    inputs += ["-ss", str(src), "-t", str(length), "-i", f"{RAW}/{clip}.mp4"]
    parts.append(f"[{i}:v]fps=30,scale=1920:980,pad=1920:1080:0:0:color=0x14213d,setsar=1,"
                 f"trim=duration={length},setpts=PTS-STARTPTS[v{i}]")
n = len(SHOTS)
chain = "".join(f"[v{i}]" for i in range(n)) + f"concat=n={n}:v=1:a=0"

# Captions: the narration, one card at a time, in the strip under the picture.
shown = [(text, a - 0.1, (cards[k + 1][1] if k + 1 < len(cards) else b + 0.6) - 0.1)
         for k, (text, a, b) in enumerate(cards)]
shown.append(("In development for Roblox", voice_end + 1.0, total))
for k, (text, a, b) in enumerate(shown):
    tf = f"{TMP}/cap{k}.txt"
    open(tf, "w", encoding="utf-8").write(text)
    chain += (f",drawtext=textfile='{tf.replace(':', chr(92) + ':')}':fontfile='C\\:/Windows/Fonts/segoeuib.ttf'"
              f":fontsize=54:fontcolor=white:x=(w-text_w)/2:y=980+(100-text_h)/2-4:enable='between(t,{a:.2f},{b:.2f})'")
chain += f",fade=t=in:st=0:d=0.5,fade=t=out:st={total - 0.8:.2f}:d=0.8,format=yuv420p[vout]"
parts.append(chain)

# Voice: the take cut at each paragraph break, with silence put in, then levelled.
V, M = n, n + 1
inputs += ["-i", f"{RAW}/audio/voice-take{TAKE}.mp3", "-i", f"{RAW}/audio/music-bed.mp3"]
edges = [0.0] + cuts + [None]
pieces = [f"aevalsrc=0:d={LEAD}:s=44100:c=stereo[sil0]"]
order = ["[sil0]"]
for k in range(len(edges) - 1):
    a, b = edges[k], edges[k + 1]
    cut = f"atrim=start={a}" + (f":end={b}" if b is not None else "")
    fade = "" if b is None else f",afade=t=out:st={b - a - 0.015:.3f}:d=0.015"
    pieces.append(f"[{V}:a]{cut},asetpts=PTS-STARTPTS,aresample=44100,aformat=channel_layouts=stereo,"
                  f"afade=t=in:st=0:d=0.015{fade}[p{k}]")
    order.append(f"[p{k}]")
    if b is not None:
        pieces.append(f"aevalsrc=0:d={GAP}:s=44100:c=stereo[gap{k}]")
        order.append(f"[gap{k}]")
parts += pieces
parts.append("".join(order) + f"concat=n={len(order)}:v=0:a=1,loudnorm=I=-15:TP=-1.5:LRA=11,"
             f"aresample=44100,apad=whole_dur={total}[voice]")

# Music: three quarters volume before and after the voice, a quarter under it.
level = (f"0.25+0.5*max(clip(({LEAD}-t)/0.5,0,1),clip((t-{voice_end + 0.3:.2f})/1.2,0,1))")
parts.append(f"[{M}:a]atrim=duration={total},aresample=44100,aformat=channel_layouts=stereo,"
             f"volume='{level}':eval=frame,afade=t=in:st=0:d=0.4,afade=t=out:st={total - 2.0:.2f}:d=2.0[music]")
parts.append("[voice][music]amix=inputs=2:normalize=0:duration=longest,"
             f"loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000,atrim=duration={total}[aout]")

cmd = [FF, "-hide_banner", "-loglevel", "error", "-y", *inputs, "-filter_complex", ";".join(parts),
       "-map", "[vout]", "-map", "[aout]", "-c:v", "libx264", "-preset", "medium", "-crf", "20",
       "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", OUT]
subprocess.run(cmd, check=True)
print(f"take {TAKE}: {total} s, voice ends {voice_end:.2f}")
for (clip, src, _, _), a, b in zip(SHOTS, starts, ends):
    print(f"  {a:6.2f}-{b:6.2f}  {clip} from {src}")
