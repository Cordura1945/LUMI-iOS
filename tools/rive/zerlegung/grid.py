import cv2, sys
img=cv2.imread(sys.argv[1]); x0,y0,x1,y1=map(int,sys.argv[3:7]); s=float(sys.argv[7]) if len(sys.argv)>7 else 1
c=img[y0:y1,x0:x1].copy(); step=int(sys.argv[8]) if len(sys.argv)>8 else 50
for x in range((x0//step+1)*step,x1,step):
    cv2.line(c,(x-x0,0),(x-x0,y1-y0),(0,255,0) if x%100 else (0,0,255),1); cv2.putText(c,str(x),(x-x0+2,12),0,0.35,(0,255,0),1)
for y in range((y0//step+1)*step,y1,step):
    cv2.line(c,(0,y-y0),(x1-x0,y-y0),(0,255,0) if y%100 else (0,0,255),1); cv2.putText(c,str(y),(2,y-y0-2),0,0.35,(0,255,0),1)
c=cv2.resize(c,None,fx=s,fy=s); cv2.imwrite(sys.argv[2],c)
