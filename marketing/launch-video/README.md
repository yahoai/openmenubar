# Launch video

Source of `../openmenubar-launch.mp4` (17 s, 1280x720, 30 fps). `anim.html` draws one frame for any time `t` through
`render(t)`, `render.py` screenshots every frame with Playwright, and ffmpeg joins them.

```bash
python3 render.py "$PWD/anim.html" /tmp/omb-frames all
ffmpeg -framerate 30 -i /tmp/omb-frames/f%04d.png -c:v libx264 -pix_fmt yuv420p -crf 18 -preset slow \
  -movflags +faststart ../openmenubar-launch.mp4
```

Posted on X on 2026-12-07 with `../launch-tweet.txt`: https://x.com/leejihoondd/status/2129853792703431136
