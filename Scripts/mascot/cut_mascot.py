"""Cuts the dog's head and bandana out of the lifted emblem.

Input:  lifted.png (output of lift_subject.swift: emblem with the background removed)
Output: Resources/Mascot.png (transparent, trimmed)
Needs numpy, pillow and scipy. Run: python cut_mascot.py lifted.png ../../Resources/Mascot.png
Steps: remove the yellow circle and swoosh by colour, remove the circle's black ring by
radius (circle fitted to the emblem's outer edge), remove the swoosh outline strand in
the lower right, then keep the largest connected shape.
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

src, dst = sys.argv[1], sys.argv[2]
rgba = np.asarray(Image.open(src).convert('RGBA')).copy()
im = rgba.astype(float) / 255
rgb, a = im[..., :3], im[..., 3]
mx, mn = rgb.max(-1), rgb.min(-1)
v = mx
s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
r_, g_, b_ = rgb[..., 0], rgb[..., 1], rgb[..., 2]
d = np.maximum(mx - mn, 1e-6)
h = np.where(mx == r_, ((g_ - b_) / d) % 6, np.where(mx == g_, (b_ - r_) / d + 2, (r_ - g_) / d + 4)) * 60

# Fit the emblem circle to the left and top edges of the lifted alpha.
A = a > 0.5
pts = [(np.nonzero(A[y])[0][0], y) for y in range(60, 300)] + [(x, np.nonzero(A[:, x])[0][0]) for x in range(60, 300)]
P = np.array(pts, float)
M = np.c_[2 * P[:, 0], 2 * P[:, 1], np.ones(len(P))]
cx, cy, c = np.linalg.lstsq(M, (P ** 2).sum(1), rcond=None)[0]
R = np.sqrt(c + cx ** 2 + cy ** 2)
print('circle', cx, cy, R)

H,W = a.shape
yy,xx = np.mgrid[0:H,0:W]; r = np.hypot(xx-cx,yy-cy)
A = a>0.5
yellow = (h>=33)&(h<=55)&(s>0.75)&(v>0.75)
# yellow-ish anti-aliased edge pixels next to yellow
yellow = yellow | (ndi.binary_dilation(yellow,iterations=1)&(h>=30)&(h<=58)&(s>0.6)&(v>0.6))
red = ((h<15)|(h>340))&(s>0.5)&(v>0.35)
dark = v<0.45
band = (r >= R - 14) & dark & ~red
keep = A & ~yellow & ~band
# Outside the circle, keep only what is near red (the bandana) to drop swoosh outlines.
near_red = ndi.binary_dilation(red, iterations=6)
keep &= (r < R - 14) | near_red
# Swoosh outline strand inside the circle (lower right): dark pixels far from any dog colour.
ang = np.degrees(np.arctan2(yy-cy, xx-cx))
content = A & ~dark & ~yellow
far = ndi.distance_transform_edt(~content) > 6
keep &= ~((ang > 5) & (ang < 70) & (r > 100) & dark & far)
near = ndi.distance_transform_edt(~content) > 3
keep &= ~((ang > 35) & (ang < 75) & (r > 150) & dark & near)
keep = ndi.binary_opening(keep, iterations=2)
lab,n = ndi.label(keep)
sizes = ndi.sum(keep,lab,range(1,n+1))
main = lab == (np.argmax(sizes)+1)
print('components',n,'kept',int(sizes.max()),'of',int(sizes.sum()))
main = ndi.binary_fill_holes(ndi.binary_closing(main, iterations=2)) & ~yellow
disk = lambda r: (np.hypot(*np.mgrid[-r:r+1,-r:r+1])<=r)
main = ndi.binary_opening(main, structure=disk(5))
lab,n = ndi.label(main); sizes = ndi.sum(main,lab,range(1,n+1)); main = lab == (np.argmax(sizes)+1)
# soft edge: blur mask slightly, combine with vision alpha
soft = ndi.gaussian_filter(main.astype(float), 0.8)
alpha = np.clip(soft*1.6-0.3,0,1) * a
out = rgba.copy(); out[...,3] = (alpha*255).astype(np.uint8)
# trim to bbox
ys,xs = np.nonzero(alpha>0.02)
box = (xs.min(), ys.min(), xs.max()+1, ys.max()+1); print('bbox',box)
img = Image.fromarray(out).crop(box)
img.save(dst)
