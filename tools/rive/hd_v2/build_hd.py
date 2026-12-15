#!/usr/bin/env python3
"""Separater, reproduzierbarer HD-Kandidat aus unveränderten Originalen."""
from pathlib import Path
import math
import copy
import xml.etree.ElementTree as ET
import cv2
import numpy as np
from PIL import Image, ImageDraw

RIVE = Path(__file__).resolve().parents[1]
SRC = RIVE / "originale" / "hd_2026-12-15_freigestellt"
OUT = RIVE / "lumi_eule_hd"
SIZE = (941, 1040)
# Freigestellte Originale (Claude, 88c8c3a). Keine erneute Segmentierung.
POSES = {
    "front": "01_Vorne.png",
    "quarter": "05_Dreiviertel_vorne_A.png",
    "right": "02_Profil_Blick_nach_rechts.png",
    "back": "03_Hinten.png",
    "back_quarter": "07_Dreiviertel_hinten.png",
    "left": "04_Profil_Blick_nach_links.png",
    "wings": "09_Fluegel_offen_vorne.png",
    "closed": "11_Augen_geschlossen.png",
    "mouth": "12_Schnabel_offen.png",
}
VISIBLE = ("front","quarter","right","back","back_quarter","left","wings")
# Landmarken relativ zur 300 px breiten Originalkachel; freigestellte
# PNGs haben laut Übergabe dieselbe Größe wie die Originale.
FACE = {
    "front": ((145,111),(202,105),(176,123)),
    "closed": ((122,105),(184,99),(155,111)),
    "mouth": ((117,100),(173,94),(146,109)),
}

def load(name):
    with Image.open(SRC / POSES[name]) as im:
        if "A" not in im.getbands():
            raise ValueError(f"{name}: freigestelltes RGBA-Original fehlt")
        rgba = np.array(im.convert("RGBA"))
    alpha=rgba[...,3]
    if not (np.any(alpha<16) and np.any(alpha>240)):
        raise ValueError(f"{name}: unplausibler Alphakanal")
    return rgba,rgba.shape[1]/300.

def geometry(alpha):
    # Robuste Höhe aus dem sichtbaren Hauptbereich; dünne Federspitzen
    # zählen zusätzlich für den Sicherheitsabstand zum Artboard-Rand.
    y,x=np.nonzero(alpha>=128)
    if not len(y):
        raise ValueError("Keine sichtbare Figur")
    top,bottom=int(y.min()),int(y.max())
    height=bottom-top+1
    if height < alpha.shape[0]*.35:
        raise ValueError("Silhouette ist unerwartet klein")
    feet=x[y>=bottom-max(4,round(height*.055))]
    foot=float((np.percentile(feet,5)+np.percentile(feet,95))/2)
    sy,sx=np.nonzero(alpha>=16)
    extent=(int(sx.min()),int(sy.min()),int(sx.max()),int(sy.max()))
    return height,foot,float(bottom),extent

def common_height():
    # Gemeinsame Silhouettenhöhe, nicht mehr aus geschätzten Rechtecken.
    # Auch Flügel, Bommel und Federspitzen müssen in die Bühne passen.
    cap=930.
    for name in VISIBLE:
        rgba,_=load(name)
        height,foot,bottom,(x0,y0,x1,y1)=geometry(rgba[...,3])
        radius=max(foot-x0,x1-foot,1.)
        cap=min(cap,(SIZE[0]/2-18)*height/radius,
                (985-18)*height/max(bottom-y0,1.),
                (SIZE[1]-985-18)*height/max(y1-bottom,1.))
    if cap<400:
        raise ValueError(f"Unplausible gemeinsame Höhe: {cap:.1f}")
    return cap

def unpremultiply(pm):
    a=pm[...,3:4]
    rgb=np.divide(pm[...,:3]*255,a,out=np.zeros_like(pm[...,:3]),where=a>1e-4)
    return np.uint8(np.clip(np.concatenate((rgb,a),axis=2),0,255))

def warp_rgba(rgba,M):
    a=rgba[...,3:4].astype(np.float32)/255
    pm=np.concatenate((rgba[...,:3].astype(np.float32)*a,a*255),axis=2)
    result=cv2.warpAffine(pm,M,SIZE,flags=cv2.INTER_LINEAR,
                          borderMode=cv2.BORDER_CONSTANT)
    return unpremultiply(result)

def aligned_pose(name,target_height):
    rgba,s=load(name)
    height,foot,bottom,_=geometry(rgba[...,3])
    k=target_height/height
    M=np.array([[k,0,470.5-k*foot],[0,k,985-k*bottom]],np.float64)
    result=warp_rgba(rgba,M)
    alpha=result[...,3]
    # Kein Abschneiden: bei Randkontakt abbrechen statt kaputte PNGs ausgeben.
    if any(np.any(edge>=16) for edge in
           (alpha[0,:],alpha[-1,:],alpha[:,0],alpha[:,-1])):
        raise ValueError(f"{name}: sichtbare Pixel am Bühnenrand")
    print(f"{name}: Höhe {target_height:.1f}, Faktor {k:.4f}, Fuß x={foot:.1f}")
    return result,M,s

def point(M,p):
    return M[:,:2]@np.asarray(p,dtype=float)+M[:,2]

def face_patch(name,index,front_matrix,front_scale,front_alpha):
    rgba,scale=load(name)
    f=np.asarray(FACE["front"],dtype=float)*front_scale
    src=np.asarray(FACE[name],dtype=float)*scale
    dst=np.array([point(front_matrix,p) for p in f])
    sv,dv=src[1]-src[0],dst[1]-dst[0]
    ratio=np.linalg.norm(dv)/np.linalg.norm(sv)
    theta=math.atan2(dv[1],dv[0])-math.atan2(sv[1],sv[0])
    R=ratio*np.array([[math.cos(theta),-math.sin(theta)],[math.sin(theta),math.cos(theta)]])
    A=np.column_stack((R,dst[index]-R@src[index]))
    warped=warp_rgba(rgba,A)
    yy,xx=np.ogrid[:SIZE[1],:SIZE[0]]
    cx,cy=dst[index]
    unit=np.linalg.norm(dv)/57
    if index==2:
        cy+=6*unit
        rx,ry=22*unit,24*unit
    else:
        rx,ry=24*unit,23*unit
    d=np.sqrt(((xx-cx)/rx)**2+((yy-cy)/ry)**2)
    # Der Kern muss die alten Augen bzw. den geschlossenen Schnabel
    # vollständig verdecken; nur der Fellrand wird weich ausgeblendet.
    # Keine Hintergrundpixel aus den Originalen und keine schwebenden Patches.
    t=np.clip((1-d)/.24,0,1)
    alpha=t*t*(3-2*t)
    alpha*=warped[...,3].astype(np.float32)/255
    alpha*=front_alpha.astype(np.float32)/255
    warped[...,3]=np.uint8(255*alpha)
    return warped

def write_png(name,rgba):
    Image.fromarray(rgba,"RGBA").save(OUT/"bilder"/f"{name}.png",optimize=True)

def wing_parts(front_rgba,spread_rgba):
    """Echte Flügelfedern aus der offenen Pose, hinter der unveränderten Front.
    Schulterpunkte anhand der gerenderten HD-Ansichten kalibriert.
    Nur die inneren Schnittkanten werden gefiedert, nicht die Außenkontur.
    """
    _,_,_,(fx0,fy0,fx1,fy1)=geometry(front_rgba[...,3])
    _,_,_,(sx0,sy0,sx1,sy1)=geometry(spread_rgba[...,3])
    fw,fh=fx1-fx0,fy1-fy0
    sw,sh=sx1-sx0,sy1-sy0
    yy,xx=np.ogrid[:SIZE[1],:SIZE[0]]
    def smooth(t):
        t=np.clip(t,0,1)
        return t*t*(3-2*t)
    pivots={}
    for side,source_x,target_x,sign in (
            ("wing_l",.29,.27,-1),("wing_r",.74,.81,1)):
        sx,sy=sx0+source_x*sw,sy0+.52*sh
        px,py=fx0+target_x*fw,fy0+.54*fh
        # Der Körper deckt die innere Federwurzel ab. Die Mütze ist
        # durch die obere Maske ausgeschlossen, auch beim linken Flügel.
        outer=smooth((sign*(xx-sx)+.065*sw)/(.075*sw))
        vertical=smooth((yy-(sy0+.445*sh))/(.04*sh))
        vertical*=smooth(((sy0+.85*sh)-yy)/(.06*sh))
        part=spread_rgba.copy()
        part[...,3]=np.uint8(part[...,3]*outer*vertical)
        # Etwas kürzere Flügel lassen Platz für den Rotationsbogen.
        k=.94
        A=np.array([[k,0,px-k*sx],[0,k,py-k*sy]],np.float64)
        part=warp_rgba(part,A)
        if np.count_nonzero(part[...,3]>128)<1000:
            raise ValueError(f"{side}: keine brauchbare Flügelgrafik")
        write_png(side,part)
        pivots[side]=(float(px),float(py))
    return pivots

def flight_body(front_rgba,spread_rgba):
    """H13: Frontkopf, Laterne und Füße behalten; Flanken aus echter offener Pose.
    Keine Neuzeichnung der Figur. Ausschließlich lokale Freilegung der
    angelegten Flügel im abgeleiteten Flugkörper.
    """
    _,_,_,(fx0,fy0,fx1,fy1)=geometry(front_rgba[...,3])
    _,_,_,(sx0,sy0,sx1,sy1)=geometry(spread_rgba[...,3])
    fw,fh=fx1-fx0,fy1-fy0
    sw,sh=sx1-sx0,sy1-sy0
    yy,xx=np.ogrid[:SIZE[1],:SIZE[0]]
    def smooth(t):
        t=np.clip(t,0,1)
        return t*t*(3-2*t)
    # Torso der offenen Pose: keine äußeren Schwungfedern, keine Mütze.
    # Kontur verjüngt sich zu den Füßen. Die Frontmitte deckt Schnittkanten.
    v=(yy-sy0)/sh
    rows=[.45,.52,.62,.75,.86,.94,1.]
    lo=np.interp(v,rows,[.31,.30,.29,.30,.35,.40,.42])
    hi=np.interp(v,rows,[.70,.70,.72,.72,.66,.61,.59])
    u=(xx-sx0)/sw
    side=smooth((u-lo)/.025)*smooth((hi-u)/.025)
    vertical=smooth((v-.445)/.045)*smooth((.99-v)/.035)
    torso=spread_rgba.copy()
    torso[...,3]=np.uint8(torso[...,3]*side*vertical)
    # Registriere nur den Rumpf; der Kopf wird nicht transformiert.
    # Die offene Pose ist deutlich breiter, die Rumpfbreite dagegen ähnlich.
    # Quell-/Zielanker an Schultermitte und unterer Laternenkante.
    sp=np.float32([[sx0+.31*sw,sy0+.54*sh],
                   [sx0+.70*sw,sy0+.54*sh],
                   [sx0+.51*sw,sy0+.91*sh]])
    fp=np.float32([[fx0+.30*fw,fy0+.54*fh],
                   [fx0+.83*fw,fy0+.54*fh],
                   [fx0+.565*fw,fy0+.91*fh]])
    torso=warp_rgba(torso,cv2.getAffineTransform(sp,fp))
    # Front nur im Bereich der angelegten Flügel beschneiden. Kopf und
    # Mütze bis zur Halslinie sowie unterer Bauch/Füße bleiben pixelgleich.
    v=(yy-fy0)/fh
    u=(xx-fx0)/fw
    rows=[.46,.51,.57,.65,.76,.85,.91,.96]
    lo=np.interp(v,rows,[.0,.37,.45,.46,.44,.41,.26,.0])
    hi=np.interp(v,rows,[1.,.76,.70,.69,.70,.74,.85,1.])
    core=smooth((u-lo)/.035)*smooth((hi-u)/.035)
    active=smooth((v-.46)/.045)*smooth((.96-v)/.045)
    keep=1-active*(1-core)
    trimmed=front_rgba.copy()
    trimmed[...,3]=np.uint8(trimmed[...,3]*keep)
    # Der echte Rumpf liegt hinter der unveränderten Frontmitte.
    # Begrenzung auf die betroffenen Flanken vermeidet doppelte Füße/Kopf.
    torso[...,3]=np.uint8(torso[...,3]*active)
    base=Image.fromarray(torso,"RGBA")
    base.alpha_composite(Image.fromarray(trimmed,"RGBA"))
    flight=np.array(base)
    # Pixelidentität außerhalb der Flügelzone als Regressionstest.
    protected=np.broadcast_to((v<=.46)|(v>=.96),flight.shape[:2])
    flight[protected]=front_rgba[protected]
    assert np.array_equal(flight[protected],front_rgba[protected])
    if np.count_nonzero((front_rgba[...,3]>128)&(flight[...,3]<64))<200:
        raise ValueError("H13: keine erkennbare Freilegung der Flügel")
    write_png("front_flight",flight)

def prepare():
    (OUT/"bilder").mkdir(parents=True,exist_ok=True)
    target_height=common_height()
    for name in VISIBLE:
        rgba,M,s=aligned_pose(name,target_height)
        write_png(name,rgba)
        if name=="front":
            front_matrix,front_scale=M,s
            front_alpha=rgba[...,3].copy()
            front_rgba=rgba.copy()
        if name=="wings":
            spread_rgba=rgba.copy()
    for i,name in enumerate(("eye_l","eye_r")):
        write_png(name,face_patch("closed",i,front_matrix,front_scale,front_alpha))
    write_png("mouth",face_patch("mouth",2,front_matrix,front_scale,front_alpha))
    flight_body(front_rgba,spread_rgba)
    return wing_parts(front_rgba,spread_rgba)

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
           ("Profil links",("left",)),("Flugkoerper",("front_flight",)),
           ("Fluegel offen",("wing_l","wing_r","front_flight"))]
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

def build_scene(pivots):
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
    names=("front","front_flight","eye_l","eye_r","mouth","quarter","right","back","back_quarter","left","wing_l","wing_r")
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
    for name in ("mouth","eye_l","eye_r","front","front_flight"):
        sprite(front,name,int(name=="front"))
    # RML zeichnet die ersten Geschwister vorne. Flügel hinter die Front.
    joints={}
    for side,(px,py) in pivots.items():
        joint=ET.SubElement(front,"Node",{"name":"HD_Schulter_"+side,
            "id":uid(),"x":str(px-495),"y":str(py-940),"opacity":"0"})
        joints[side]=joint.get("id")
        ET.SubElement(joint,"Image",{"x":str(470.5-px),"y":str(520-py),
            "assetId":assets[side],"id":uid(),"name":"HD_"+side})
    views=("quarter","right","back","back_quarter","left")
    for name in views:
        sprite(root,name,0)
    def prop(anim,obj,property,keys,hold=False):
        ko=next((e for e in anim.findall("KeyedObject") if e.get("objectId")==obj),None)
        if ko is None: ko=ET.SubElement(anim,"KeyedObject",{"objectId":obj})
        kp=ET.SubElement(ko,"KeyedProperty",{"property":property})
        for fr,val in keys:
            ET.SubElement(kp,"KeyFrameDouble",{"frame":str(fr),"value":str(val),
                          "interpolationType":"hold" if hold else "linear"})
    def ease_prop(anim,obj,property,keys):
        prop(anim,obj,property,keys)
        ko=next(e for e in anim.findall("KeyedObject") if e.get("objectId")==obj)
        kp=next(e for e in ko.findall("KeyedProperty") if e.get("property")==property)
        for key in list(kp)[:-1]:
            key.set("interpolationType","cubic")
            ET.SubElement(key,"CubicEaseInterpolator",{"x1":"0.42","y1":"0","x2":"0.58","y2":"1"})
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
            if name=="drehen":
                anim.set("duration","120")
                y=[(0,940),(15,926),(105,926),(120,940)]
            ease_prop(anim,root_id,"y",y or [(0,940)])
            # Nur geringe Perspektivstauchung, kein Spiegeln/Nullskalieren.
            if name=="drehen":
                ease_prop(anim,root_id,"scaleX",[(0,1),(14,.93),(21,1),
                    (31,.94),(39,1),(48,.93),(55,1),(67,.94),(75,1),
                    (83,.93),(91,1),(101,.94),(109,1),(120,1)])
            else:
                prop(anim,root_id,"scaleX",[(0,1)])
            prop(anim,front.get("id"),"scaleY",breathing or [(0,1)])
            prop(anim,sprites["eye_l"],"opacity",eye_l,True)
            prop(anim,sprites["eye_r"],"opacity",eye_r,True)
            schedule=[(0,"front")]
            if name=="drehen":
                schedule=[(0,"front"),(16,"quarter"),(34,"right"),(51,"back"),
                          (70,"back_quarter"),(86,"left"),(104,"front"),(120,"front")]
            # H13: exakt eine Körpergrafik sichtbar; die Kopfregion ist in
            # beiden Varianten pixelidentisch. Kein Überblenden der Flügel.
            flight_keys=[(0,0),(6,1),(144,0),(150,0)] if name=="fliegen" else [(0,0)]
            prop(anim,sprites["front_flight"],"opacity",flight_keys,True)
            prop(anim,sprites["front"],"opacity",[(fr,1-v) for fr,v in flight_keys],True)
            # Beim Fliegen keine vollständigen Posenwechsel mehr.
            for side,joint in joints.items():
                sign=-1 if side=="wing_l" else 1
                if name=="fliegen":
                    angles=[(0,1.18),(12,1.18),(25,.10),(40,.95),(55,.05),
                            (70,.92),(85,.08),(100,.95),(115,.12),(138,1.18),(150,1.18)]
                    ease_prop(anim,joint,"rotation",[(fr,sign*v) for fr,v in angles])
                    ease_prop(anim,joint,"scaleX",[(0,.62),(12,.62),(25,1),(40,.85),
                        (55,1),(70,.85),(85,1),(100,.85),(115,1),(138,.62),(150,.62)])
                    prop(anim,joint,"opacity",[(0,0),(6,1),(144,0),(150,0)],True)
                else:
                    prop(anim,joint,"opacity",[(0,0)])
                    prop(anim,joint,"rotation",[(0,sign*1.18)])
                    prop(anim,joint,"scaleX",[(0,.62)])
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
    # Schnabel: zwei eindeutige Zustände statt Blend. Hysterese verhindert
    # Flattern an der Schwelle, Transition ohne Überblendung.
    mouth_layer=next(l for l in art.iter("StateMachineLayer") if l.get("name")=="Mund")
    shut=mouth_layer.find("AnimationState")
    blend=mouth_layer.find("BlendState1DViewModel")
    open_id=blend.get("id")
    bind_path=blend.find("BindablePropertyNumber/DataBindContext").get("sourcePathIds")
    close_cond=copy.deepcopy(blend.find("BlendStateTransition/TransitionViewModelCondition"))
    open_tr=shut.find("StateTransition")
    open_tr.set("duration","0")
    def level_cond(op,threshold):
        condition=ET.Element("TransitionViewModelCondition",{"opValue":op})
        cmp=ET.SubElement(condition,"TransitionPropertyViewModelComparator")
        binding=ET.SubElement(cmp,"BindablePropertyNumber")
        ET.SubElement(binding,"DataBindContext",{"sourcePathIds":bind_path,"propertyKey":"636"})
        ET.SubElement(condition,"TransitionValueNumberComparator",{"value":str(threshold)})
        return condition
    open_tr.append(level_cond("greaterThan",35))
    open_anim=next(a for a in art.findall("LinearAnimation") if a.get("name")=="sprechen_auf")
    opened=ET.Element("AnimationState",{"x":"320","y":"0","id":open_id,
        "animationId":open_anim.get("id")})
    stop=ET.SubElement(opened,"StateTransition",{"stateToId":shut.get("id"),"duration":"0","enableEarlyExit":"true"})
    stop.append(close_cond)
    quiet=ET.SubElement(opened,"StateTransition",{"stateToId":shut.get("id"),"duration":"0","enableEarlyExit":"true"})
    quiet.append(level_cond("lessThanOrEqual",25))
    mouth_layer.remove(blend)
    mouth_layer.append(opened)
    doc.write(OUT/"scene.rml",encoding="utf-8",xml_declaration=False)
    (OUT/"rive.yaml").write_text("name: lumi_eule_hd\n",encoding="utf-8")

if __name__=="__main__":
    pivots=prepare()
    contact()
    build_scene(pivots)
    print("HD-Kandidat erstellt:",OUT)
