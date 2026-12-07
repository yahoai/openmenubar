import sys, os
from playwright.sync_api import sync_playwright
src, out, mode = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(out, exist_ok=True)
times = [float(x) for x in mode.split(',')] if mode != 'all' else [i/30 for i in range(int(17*30))]
with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_page(viewport={'width':1280,'height':720}, device_scale_factor=1)
    pg.goto('file://'+src); pg.wait_for_timeout(500)
    for i,t in enumerate(times):
        pg.evaluate(f'render({t})')
        pg.screenshot(path=f'{out}/f{i:04d}.png')
    b.close()
