# python3 -I pxcontrast.py <png> <x0 y0 x1 y1 in screenshot px> : darkest pixel in the box vs the box's most common (page) colour
import sys; from PIL import Image; from collections import Counter
im=Image.open(sys.argv[1]).convert('RGB'); b=tuple(int(v) for v in sys.argv[2:6]); px=list(im.crop(b).getdata())
L=lambda p: sum(w*((c/255)/12.92 if c/255<=0.04045 else (((c/255)+0.055)/1.055)**2.4) for w,c in zip((.2126,.7152,.0722),p))
bg=Counter(px).most_common(1)[0][0]; fg=min(px,key=L); hi,lo=sorted([L(bg),L(fg)],reverse=True)
print('bg #%02X%02X%02X'%bg,'text #%02X%02X%02X'%fg,'ratio %.2f'%((hi+.05)/(lo+.05)))
