import cv2, numpy as np, sys
import os
img=cv2.imread(sys.argv[1])
OUT=sys.argv[2] if len(sys.argv)>2 else '.'
H,W=img.shape[:2]
crop=img[:1220]
mask=np.zeros(crop.shape[:2],np.uint8)
rect=(60,220,830,990)
bgd=np.zeros((1,65));fgd=np.zeros((1,65))
cv2.grabCut(crop,mask,rect,bgd,fgd,6,cv2.GC_INIT_WITH_RECT)
m=np.where((mask==1)|(mask==3),255,0).astype(np.uint8)
# keep largest component
n,lab,st,_=cv2.connectedComponentsWithStats(m)
k=1+np.argmax(st[1:,4]); m=np.where(lab==k,255,0).astype(np.uint8)
m=cv2.morphologyEx(m,cv2.MORPH_CLOSE,np.ones((7,7),np.uint8))
# fill holes
ff=m.copy(); h,w=m.shape; mm=np.zeros((h+2,w+2),np.uint8); cv2.floodFill(ff,mm,(0,0),255); m=m|cv2.bitwise_not(ff)
cv2.imwrite(os.path.join(OUT,'maske_eule.png'),m)
vis=crop.copy(); vis[m==0]=(0,255,0); cv2.imwrite(os.path.join(OUT,'maske_kontrolle.jpg'),vis)
