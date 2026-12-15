import math, random, sys
random.seed(3)
out = sys.argv[1]; L = []; n = [0]
def cap(frames):
    for _ in range(frames):
        L.append('advance 2'); L.append(f'screenshot {out}/f{n[0]:05d}.png'); n[0] += 1
def d(s): L.append('data ' + s)
cap(40)
d('wake=1'); cap(70)
d('mood=neugierig'); d('isListening=true'); cap(60)
d('isListening=false'); d('mood=froh'); d('isSpeaking=true')
for i in range(90):
    t = i / 30
    lvl = max(0, math.sin(t * 2 * math.pi * 3.1)) * (0.6 + 0.4 * random.random()) * 100
    if 1.4 < t < 1.7: lvl = 0
    d(f'speechLevel={lvl:.0f}'); cap(1)
d('isSpeaking=false'); d('speechLevel=0'); d('mood=lachen'); d('cheer=1'); cap(50)
d('mood=ueberrascht'); cap(30)
d('mood=froh'); d('fly=1'); cap(85)
d('spin=1'); cap(45)
for m in ['traurig', 'nachdenklich', 'schuechtern', 'wach', 'ruhig']:
    d('mood=' + m); cap(32)
d('mood=muede'); cap(35)
d('sleep=1'); cap(100)
L.append('quit')
print('\n'.join(L))
