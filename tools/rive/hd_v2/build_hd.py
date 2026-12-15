#!/usr/bin/env python3
"""Separater, reproduzierbarer HD-Kandidat aus unveränderten Originalen."""
from pathlib import Path
import math
import xml.etree.ElementTree as ET
import cv2
import numpy as np
from PIL import Image, ImageDraw

RIVE = Path(__file__).resolve().parents[1]
SRC = RIVE / "originale" / "hd_2026-12-15"
OUT = RIVE / "lumi_eule_hd"
SIZE = (941, 1040)
# Koordinaten relativ zur 300 px breiten Kachel im HD-Kontaktblatt:
# Silhouettenrechteck und Fußpunkt; auf Originalauflösung umgerechnet.
POSES = {
    "front": ("01_Vorne.png", (53,10,271,261), (176,258)),
    "quarter": ("05_Dreiviertel_vorne_A.png", (50,7,267,259), (174,255)),
    "right": ("02_Profil_Blick_nach_rechts.png", (64,10,252,262), (167,258)),
    "back": ("03_Hinten.png", (39,9,254,260), (140,256)),
    "back_quarter": ("07_Dreiviertel_hinten.png", (55,7,263,259), (155,255)),
    "left": ("04_Profil_Blick_nach_links.png", (54,9,246,260), (137,256)),
    "wings": ("09_Fluegel_offen_vorne.png", (28,4,295,247), (165,242)),
    "closed": ("11_Augen_geschlossen.png", (33,4,251,259), (155,255)),
    "mouth": ("12_Schnabel_offen.png", (23,3,244,260), (145,255)),
}
# Augenmitten und obere Schnabelmitte; Startwerte aus dem Kontaktblatt.
FACE = {
    "front": ((145,111),(202,105),(177,123)),
    "closed": ((120,104),(185,98),(155,111)),
    "mouth": ((117,100),(173,94),(146,109)),
}

def load(name):
    file, box, foot = POSES[name]
    rgb = np.asarray(Image.open(SRC / file).convert("RGB"))
    s = rgb.shape[1]/300.
    return rgb, s, np.array(box)*s, np.array(foot)*s

def matte(name):
    rgb,s,box,foot=load(name)
    h,w=rgb.shape[:2]
    shrink=min(1.,900./max(h,w))
    small=cv2.resize(rgb,(round(w*shrink),round(h*shrink)),interpolation=cv2.INTER_AREA)
    sh,sw=small.shape[:2]
    x0,y0,x1,y1=np.round(box*shrink).astype(int)
    x0,y0=max(1,x0),max(1,y0)
    x1,y1=min(sw-1,x1),min(sh-1,y1)
    if x1<=x0 or y1<=y0:
        raise ValueError(f"{name}: ungültiger Silhouettenbereich")
    mask=np.full((sh,sw),cv2.GC_BGD,np.uint8)
    mask[y0:y1,x0:x1]=cv2.GC_PR_BGD
    cv2.ellipse(mask,((x0+x1)//2,int(y0+.57*(y1-y0))),
                (max(1,int(.28*(x1-x0))),max(1,int(.37*(y1-y0)))),
                0,0,360,cv2.GC_PR_FGD,-1)
    b=small.astype(np.int16)
    blue=(b[...,2]>b[...,0]+12)&(b[...,2]>b[...,1]+5)
    inside=np.zeros_like(blue)
    inside[y0:y1,x0:x1]=True
    mask[blue&inside]=cv2.GC_FGD
    bg,fg=np.zeros((1,65),np.float64),np.zeros((1,65),np.float64)
    cv2.setRNGSeed(7)
    cv2.grabCut(small,mask,None,bg,fg,5,cv2.GC_INIT_WITH_MASK)
    binary=np.uint8((mask==cv2.GC_FGD)|(mask==cv2.GC_PR_FGD))
    count,labels,stats,_=cv2.connectedComponentsWithStats(binary,connectivity=8)
    if count<2:
        raise ValueError(f"{name}: kein Vordergrund")
    label=1+np.argmax(stats[1:,cv2.CC_STAT_AREA])
    binary=np.uint8(labels==label)*255
    binary=cv2.morphologyEx(binary,cv2.MORPH_CLOSE,np.ones((5,5),np.uint8))
    alpha=cv2.resize(binary,(w,h),interpolation=cv2.INTER_LINEAR)
    alpha=cv2.GaussianBlur(alpha,(0,0),.85)
    if not .12<np.mean(alpha>128)<.85:
        raise ValueError(f"{name}: unplausible Silhouette")
    return rgb,alpha,s,box,foot

def unpremultiply(pm):
    a=pm[...,3:4]
    rgb=np.divide(pm[...,:3]*255,a,out=np.zeros_like(pm[...,:3]),where=a>1e-4)
    return np.uint8(np.clip(np.concatenate((rgb,a),axis=2),0,255))

def aligned_pose(name):
    rgb,alpha,s,box,foot=matte(name)
    # Gemeinsame Höhe für alle Ansichten; Flügel dürfen am Rand nicht abschneiden.
    # Begrenzung anhand der konservativen Rechtecke aus der Übersicht.
    visible=("front","quarter","right","back","back_quarter","left","wings")
    max_height=min((SIZE[0]/2-14)*(POSES[n][2][1]-POSES[n][1][1])/
                   max(POSES[n][2][0]-POSES[n][1][0],POSES[n][1][2]-POSES[n][2][0])
                   for n in visible)
    k=min(930.,max_height)/(foot[1]-box[1])
    M=np.array([[k,0,470.5-k*foot[0]],[0,k,985-k*foot[1]]],np.float64)
    a=alpha[...,None].astype(np.float32)/255
    pm=np.concatenate((rgb.astype(np.float32)*a,a*255),axis=2)
    result=cv2.warpAffine(pm,M,SIZE,flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_CONSTANT)
    return unpremultiply(result),M,s

def point(M,p):
    return M[:,:2]@np.asarray(p,dtype=float)+M[:,2]

def face_patch(name,index,front_matrix,front_scale):
    rgb,scale,_,_=load(name)
    f=np.asarray(FACE["front"],dtype=float)*front_scale
    src=np.asarray(FACE[name],dtype=float)*scale
    dst=np.array([point(front_matrix,p) for p in f])
    sv,dv=src[1]-src[0],dst[1]-dst[0]
    ratio=np.linalg.norm(dv)/np.linalg.norm(sv)
    theta=math.atan2(dv[1],dv[0])-math.atan2(sv[1],sv[0])
    R=ratio*np.array([[math.cos(theta),-math.sin(theta)],[math.sin(theta),math.cos(theta)]])
    A=np.column_stack((R,dst[index]-R@src[index]))
    warped=cv2.warpAffine(rgb,A,SIZE,flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_CONSTANT)
    yy,xx=np.ogrid[:SIZE[1],:SIZE[0]]
    cx,cy=dst[index]
    unit=np.linalg.norm(dv)/57
    if index==2:
        cy+=6*unit
        rx,ry=24*unit,25*unit
    else:
        rx,ry=25*unit,23*unit
    d=np.sqrt(((xx-cx)/rx)**2+((yy-cy)/ry)**2)
    t=np.clip((1-d)/.28,0,1)
    alpha=np.uint8(255*t*t*(3-2*t))
    return np.dstack((warped,alpha))

def write_png(name,rgba):
    Image.fromarray(rgba,"RGBA").save(OUT/"bilder"/f"{name}.png",optimize=True)

def prepare():
    (OUT/"bilder").mkdir(parents=True,exist_ok=True)
    for name in ("front","quarter","right","back","back_quarter","left","wings"):
        rgba,M,s=aligned_pose(name)
        write_png(name,rgba)
        if name=="front":
            front_matrix,front_scale=M,s
    for i,name in enumerate(("eye_l","eye_r")):
        write_png(name,face_patch("closed",i,front_matrix,front_scale))
    write_png("mouth",face_patch("mouth",2,front_matrix,front_scale))

def compose(*names):
    im=Image.new("RGBA",SIZE)
    for name in names:
        with Image.open(OUT/"bilder"/f"{name}.png") as layer:
            im.alpha_composite(layer)
    return im

def contact():
    poses=[("Wach",("front",)),("Augen zu",("front","eye_l","eye_r")),
           ("Schnabel auf",("front","mouth")),
           ("Augen zu + Schnabel auf",("front","eye_l","eye_r","mouth")),
           ("Dreiviertel",("quarter",)),("Profil rechts",("right",)),
           ("Ruecken",("back",)),("Ruecken schraeg",("back_quarter",)),
           ("Profil links",("left",)),("Fluegel offen",("wings",))]
    sheet=Image.new("RGB",(1200,1065),(242,238,230))
    draw=ImageDraw.Draw(sheet)
    for i,(label,names) in enumerate(poses):
        tile=compose(*names)
        tile.thumbnail((285,315),Image.Resampling.LANCZOS)
        x=(i%4)*300+(300-tile.width)//2
        y=(i//4)*355+25
        sheet.paste(tile,(x,y),tile)
        draw.text(((i%4)*300+8,(i//4)*355+5),label,fill=(30,30,30))
    sheet.save(OUT/"kontaktblatt.jpg",quality=95)

def build_scene():
    # State Machine und ViewModel aus der vorhandenen Szene übernehmen.
    doc=ET.parse(RIVE/"lumi_eule"/"scene.rml")
    top=doc.getroot()
    art=top.find("Artboard")
    old_stage=art.find("Node[@name='Buehne']")
    old_root=old_stage.find("Node[@name='Wurzel']")
    old_ids={e.get("name"):e.get("id") for e in old_root.iter() if e.get("id")}
    root_id=old_root.get("id")
    next_id=max(int(e.get("id").split(":")[-1]) for e in top.iter()
                if e.get("id") and e.get("id").startswith("0:"))+1
    def uid():
        nonlocal next_id
        n=next_id
        next_id+=1
        return f"0:{n}"
    pos=list(art).index(old_stage)
    art.remove(old_stage)
    for a in list(top.findall("ImageAsset")):
        top.remove(a)
    names=("front","eye_l","eye_r","mouth","quarter","right","back","back_quarter","left","wings")
    assets={name:uid() for name in names}
    for name in names:
        top.insert(list(top).index(art)+1,ET.Element("ImageAsset",{
            "file":f"bilder/{name}.png","name":name,"id":assets[name]}))
    stage=ET.Element("Node",dict(old_stage.attrib))
    art.insert(pos,stage)
    root=ET.SubElement(stage,"Node",dict(old_root.attrib))
    front=ET.SubElement(root,"Node",{"name":"HD_Front","id":uid(),"x":"0","y":"0"})
    sprites={}
    def sprite(parent,name,opacity):
        # Alle Assets sind auf demselben Artboard registriert.
        e=ET.SubElement(parent,"Image",{"x":"-24.5","y":"-420","assetId":assets[name],
                       "id":uid(),"name":"HD_"+name,"opacity":str(opacity)})
        sprites[name]=e.get("id")
    for name in ("mouth","eye_l","eye_r","front"):
        sprite(front,name,int(name=="front"))
    views=("quarter","right","back","back_quarter","left","wings")
    for name in views:
        sprite(root,name,0)
    def prop(anim,obj,property,keys,hold=False):
        ko=next((e for e in anim.findall("KeyedObject") if e.get("objectId")==obj),None)
        if ko is None: ko=ET.SubElement(anim,"KeyedObject",{"objectId":obj})
        kp=ET.SubElement(ko,"KeyedProperty",{"property":property})
        for fr,val in keys:
            ET.SubElement(kp,"KeyFrameDouble",{"frame":str(fr),"value":str(val),
                          "interpolationType":"hold" if hold else "linear"})
    def old_track(anim,name,property):
        for ko in anim.findall("KeyedObject"):
            if ko.get("objectId")==old_ids.get(name):
                for kp in ko.findall("KeyedProperty"):
                    if kp.get("property")==property:
                        return kp
        return None
    def values(kp):
        return [(int(k.get("frame")),float(k.get("value"))) for k in kp
                if k.tag=="KeyFrameDouble"] if kp is not None else []
    def eye_keys(anim,side,default):
        seq=values(old_track(anim,"Auge_"+side,"opacity"))
        return [(fr,int(v<.5)) for fr,v in seq] if seq else [(0,default)]
    behaviors={"schlafen","aufwachen","wach","zuhoeren","freuen","fliegen","drehen","einschlafen"}
    for anim in art.findall("LinearAnimation"):
        name=anim.get("name")
        eye_l=eye_keys(anim,"L",int(name=="schlafen"))
        eye_r=eye_keys(anim,"R",int(name=="schlafen"))
        y=values(old_track(anim,"Wurzel","y"))
        breathing=values(old_track(anim,"Koerper","scaleY"))
        for ko in list(anim.findall("KeyedObject")):
            anim.remove(ko)
        if name in behaviors:
            prop(anim,root_id,"y",y or [(0,940)])
            prop(anim,front.get("id"),"scaleY",breathing or [(0,1)])
            prop(anim,sprites["eye_l"],"opacity",eye_l,True)
            prop(anim,sprites["eye_r"],"opacity",eye_r,True)
            schedule=[(0,"front")]
            if name=="drehen":
                schedule=[(0,"front"),(8,"quarter"),(17,"right"),(27,"back"),
                          (38,"back_quarter"),(48,"left"),(59,"front"),(72,"front")]
            elif name=="fliegen":
                schedule=[(0,"front"),(10,"wings"),(33,"front"),(47,"wings"),
                          (70,"front"),(84,"wings"),(108,"front"),(120,"wings"),
                          (142,"front")]
            prop(anim,front.get("id"),"opacity",[(fr,int(v=="front")) for fr,v in schedule],True)
            for view in views:
                prop(anim,sprites[view],"opacity",[(fr,int(v==view)) for fr,v in schedule],True)
        elif name in ("sprechen_zu","sprechen_auf"):
            prop(anim,sprites["mouth"],"opacity",[(0,int(name=="sprechen_auf"))],True)
        elif name.startswith("stimmung_"):
            angle={"neugierig":.035,"nachdenklich":-.028,"traurig":-.018,
                   "schuechtern":.024,"muede":-.012,"froh":.012}.get(name[9:],0)
            prop(anim,front.get("id"),"rotation",[(0,angle)])
    for layer in art.iter("StateMachineLayer"):
        if layer.get("name")=="Verhalten":
            for tr in layer.iter("StateTransition"):
                tr.set("duration","0")
    doc.write(OUT/"scene.rml",encoding="utf-8",xml_declaration=False)
    (OUT/"rive.yaml").write_text("name: lumi_eule_hd\n",encoding="utf-8")

if __name__=="__main__":
    prepare()
    contact()
    build_scene()
    print("HD-Kandidat erstellt:",OUT)
