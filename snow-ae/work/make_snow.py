from pathlib import Path
import math
import subprocess
import numpy as np

side = 1080
frames = 301
rng = np.random.default_rng(855)
# Far, intermediate, and close flakes have different scale, speed and softness.
particles = []
for count, sigma_range, speed_range, level_range in [
    (490, (0.50, 1.10), (27, 74), (53, 134)),
    (345, (0.95, 1.90), (63, 135), (87, 190)),
    (75, (1.75, 3.30), (115, 214), (64, 162)),
]:
    for _ in range(count):
        radius = rng.uniform(*sigma_range)
        speed = rng.uniform(*speed_range)
        drift = rng.uniform(10, 36) + speed * 0.10
        level = rng.uniform(*level_range)
        blur_x = radius * rng.uniform(.87, 1.06)
        blur_y = radius * rng.uniform(.95, 1.33) + speed * .005
        margin = math.ceil(max(blur_x, blur_y) * 2.8)
        sy, sx = np.mgrid[-margin:margin+1, -margin:margin+1]
        sprite = np.exp(-0.5 * ((sx / blur_x) ** 2 + (sy / blur_y) ** 2))
        particles.append((rng.uniform(0, 1128), rng.uniform(0, 1128), speed, drift,
                          rng.uniform(0, math.tau), rng.uniform(.7, 1.7), level,
                          margin, sprite.astype(np.float32)))
path = Path('outputs/Kling Snow/Footage/Snow.mp4')
cmd = ['ffmpeg', '-hide_banner', '-loglevel', 'error', '-nostdin', '-y',
       '-f', 'rawvideo', '-pix_fmt', 'gray', '-s', '1080x1080', '-r', '30',
       '-i', '-', '-an', '-c:v', 'libx264', '-preset', 'fast', '-crf', '12',
       '-vf', 'scale=in_range=full:out_range=tv,format=yuv420p',
       '-movflags', '+faststart', str(path)]
with subprocess.Popen(cmd, stdin=subprocess.PIPE) as encoder:
    for frame in range(frames):
        t = frame / 30
        snow = np.zeros((side, side), dtype=np.float32)
        gust = 11 * math.sin(t * .56) + 7 * math.sin(t * 1.22)
        for x0,y0,speed,drift,phase,frequency,level,r,sprite in particles:
            x = (x0 + drift*t + gust + 9*math.sin(phase+t*frequency)) % 1128 - 24
            y = (y0 + speed*t + 1.8*math.sin(phase+t*2)) % 1128 - 24
            ix, iy = math.floor(x), math.floor(y)
            dx, dy = x-ix, y-iy
            brightness = level * (.87 + .13 * math.sin(phase+t*.72))
            for ox,oy,weight in [(0,0,(1-dx)*(1-dy)), (1,0,dx*(1-dy)),
                                  (0,1,(1-dx)*dy), (1,1,dx*dy)]:
                x1,y1=ix+ox-r,iy+oy-r
                x2,y2=x1+2*r+1,y1+2*r+1
                xa,ya=max(0,x1),max(0,y1)
                xb,yb=min(side,x2),min(side,y2)
                if xa < xb and ya < yb:
                    snow[ya:yb,xa:xb] += sprite[ya-y1:yb-y1,xa-x1:xb-x1] * (brightness*weight)
        encoder.stdin.write(np.clip(snow, 0, 255).astype('uint8').tobytes())
    encoder.stdin.close()
    if encoder.wait():
        raise SystemExit('Snow encoder failed')
