#!/usr/bin/env python3
"""Regenerates wallpaper.png: dark indigo waves traced from the reference mockup."""
import os
import numpy as np
from PIL import Image

W, H = 2880, 1800
RW, RH = 1340.0, 702.0            # reference panel size the curves are traced in
x = np.linspace(0, RW, W)
y = np.linspace(0, RH, H)[:, None]


def curve(pts):
    """Smooth C1 curve (monotone-ish cubic Hermite) through the traced points."""
    px, py = np.array(pts, float).T
    d = np.gradient(py, px)
    i = np.clip(np.searchsorted(px, x) - 1, 0, len(px) - 2)
    h = px[i + 1] - px[i]
    t = (x - px[i]) / h
    v = ((1 + 2*t)*(1-t)**2*py[i] + t*(1-t)**2*h*d[i]
         + t*t*(3-2*t)*py[i+1] + t*t*(t-1)*h*d[i+1])
    k = np.hanning(81); k /= k.sum()
    return np.convolve(np.pad(v, 40, mode="edge"), k, "valid")


def bump(c, w, lo=0.0):
    return lo + (1 - lo) * np.exp(-((x - c) / w) ** 2)


crest = curve([(-200, 330), (120, 350), (250, 369), (330, 352), (400, 344), (470, 355), (560, 367),
               (640, 354), (740, 313), (840, 252), (940, 172), (1040, 83), (1150, -2), (1300, -105), (1500, -200)])
fold = curve([(400, 380), (560, 372), (680, 338), (760, 300), (860, 263), (990, 226), (1090, 192),
              (1190, 150), (1270, 125), (1340, 119), (1500, 119)])
low = curve([(-100, 800), (200, 690), (440, 518), (600, 430), (700, 378), (800, 336), (900, 317), (1010, 311),
             (1100, 321), (1190, 343), (1290, 368), (1340, 374), (1500, 384)])
left = curve([(-200, 690), (0, 580), (100, 512), (200, 440), (300, 372), (350, 352), (420, 372), (520, 381), (640, 372), (1500, 360)])

BASE = np.array([25, 29, 44.])
PURPLE, VIOLET, BLUE = (np.array(c, float) for c in ([138, 78, 152], [92, 62, 122], [62, 78, 150]))
img = np.ones((H, W, 3)) * BASE
img += (np.array([7, 8, 20.]) * np.exp(-(((x - 420) / 520)**2 + ((y - 230) / 230)**2))[..., None])


def add(a, color):
    global img
    img = img + a[..., None] * color


def sheet(c, side, reach, amp):
    """Light that starts on a curve and fades away on one side of it."""
    d = (c - y) * side
    return np.where(d >= 0, np.exp(-np.clip(d, 0, None) / reach), 0) * amp


def line(c, width, amp):
    return np.exp(-((y - c) / width) ** 2) * amp


add(sheet(crest, 1, 95, .30 * bump(870, 270)), PURPLE)
add(sheet(crest, 1, 28, .24 * bump(850, 190)), PURPLE)
add(sheet(crest, 1, 75, .17 * bump(400, 190)), BLUE)
between = np.clip((y - crest) / 4, 0, 1) * np.clip((fold - y) / 1.5, 0, 1)
add(between * np.exp(-np.clip(fold - y, 0, None) / 85) * .40 * bump(1080, 270), BLUE)
add(between * .10 * bump(1000, 300), PURPLE)
add(sheet(low, -1, 85, .25 * bump(1180, 260)), PURPLE)
add(sheet(low, -1, 190, .13 * bump(900, 420)), VIOLET)
add(sheet(left, -1, 70, .17 * bump(280, 190)), VIOLET)
add(line(crest, 1.1, .42 * bump(850, 260) + .20 * bump(400, 110)), np.array([205, 150, 225.]))
add(line(fold, 1.0, .20 * bump(1080, 220)), np.array([120, 140, 230.]))
add(line(low, 1.0, .38 * bump(1040, 170) + .10 * bump(640, 190)), np.array([200, 145, 220.]))
add(line(left, .9, .12 * bump(240, 130)), np.array([170, 120, 200.]))

img += np.random.default_rng(7).normal(0, .9, (H, W, 1))   # dither, avoids banding
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "wallpaper.png")
Image.fromarray(np.clip(img, 0, 255).astype("uint8")).save(out, optimize=True)
print(out)
