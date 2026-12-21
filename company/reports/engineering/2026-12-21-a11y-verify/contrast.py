def rgb(h): return ((h>>16)&255,(h>>8)&255,h&255)
def lin(c):
    c/=255; return c/12.92 if c<=0.03928 else ((c+0.055)/1.055)**2.4
def L(c): r,g,b=map(lin,c); return .2126*r+.7152*g+.0722*b
def cr(a,b):
    la,lb=L(a),L(b); hi,lo=max(la,lb),min(la,lb); return (hi+.05)/(lo+.05)
def mix(fg,bg,a): return tuple(a*f+(1-a)*b for f,b in zip(fg,bg))
P={'bg':(0xEFE7D7,0x242321),'ink2':(0x55534E,0xC4BAA8),'ink3':(0x6A675F,0xA59D8E),
   'accent':(0x45522F,0xB7C792),'positive':(0x4E6233,0xAFC283),'warn':(0x8A5A10,0xD9B98C),'stationBlue':(0x2E6E8E,0x2E6E8E)}
# kickerInk: warn-tinted steps (income..mapped): dark->warn, light->ink2; connect/concierge/modules ink2; default tint
# which tint per step? print all 4 chapters, with code's kicker choice by chapter (assume tint chapters)
sel={'warn':('ink2','warn'),'stationBlue':('ink2','ink2'),'positive':('positive','positive'),'accent':('accent','accent')}
print("see tint mapping in OnboardingFlow separately")
for m,mn in ((0,'light'),(1,'dark')):
    bg=rgb(P['bg'][m])
    for t in ('warn','stationBlue','positive','accent'):
        comp=mix(rgb(P[t][m]),bg,.13)
        tint_on_tint=cr(rgb(P[t][m]),comp)
        k=sel[t][m]
        kr=cr(rgb(P[k][m]),comp)
        print(f"{mn:5} {t:12} bg#{''.join('%02X'%round(x) for x in comp)} tint-as-text {tint_on_tint:5.2f}  kicker({k}) {kr:5.2f} {'PASS' if kr>=4.5 else 'FAIL'}  ink2 {cr(rgb(P['ink2'][m]),comp):5.2f} {'PASS' if cr(rgb(P['ink2'][m]),comp)>=4.5 else 'FAIL'}  ink3 {cr(rgb(P['ink3'][m]),comp):5.2f}")
