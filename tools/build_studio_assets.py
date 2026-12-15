import bpy
import numpy as np
from pathlib import Path
from math import sin, cos, pi, tau, sqrt
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/"frontend"/"assets"
SRC=ROOT/"assets_source"
OUT.mkdir(exist_ok=True)
SRC.mkdir(exist_ok=True)
RNG=np.random.default_rng(3401)

def mat(name, color, metal=0., rough=.45, texture=None):
    m=bpy.data.materials.new(name)
    m.diffuse_color=(*color,1)
    m.use_nodes=True
    n=m.node_tree.nodes.get("Principled BSDF")
    n.inputs["Base Color"].default_value=(*color,1)
    n.inputs["Metallic"].default_value=metal
    n.inputs["Roughness"].default_value=rough
    if texture:
        t=m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image=texture
        m.node_tree.links.new(t.outputs["Color"],n.inputs["Base Color"])
    return m

def image(name,rgb):
    h,w,_=rgb.shape
    im=bpy.data.images.new(name,width=w,height=h,alpha=True)
    rgba=np.concatenate((np.clip(rgb,0,1),np.ones((h,w,1))),axis=2).astype(np.float32)
    im.pixels.foreach_set(rgba.ravel())
    im.pack()
    return im

def grain(name,base,amount=.045):
    h,w=256,512
    noise=RNG.normal(0,amount,(h,w))*.5+RNG.normal(0,amount,(h,1))
    return image(name,np.array(base)[None,None,:]+noise[:,:,None])

STEEL=mat("Bead blasted 304 steel",(.48,.52,.57),.76,.36,grain("Steel micrograin",(.48,.52,.57)))
ALU=mat("Anodized aluminum",(.69,.72,.75),.75,.31,grain("Aluminium brushing",(.69,.72,.75),.027))
BLACK=mat("Black anodized alloy",(.035,.047,.056),.48,.38)
RUBBER=mat("EPDM rubber",(.027,.027,.031),0,.84)
BRASS=mat("Turned brass",(.67,.45,.19),.73,.31,grain("Fine brass machining",(.67,.45,.19),.028))
COPPER=mat("Electrolytic copper",(.75,.31,.15),.81,.32)
GOLD=mat("Gold thermal blanket",(.88,.58,.12),.77,.37,grain("Gold foil",(.88,.58,.12),.075))
BLUE=mat("Navy anodized coating",(.025,.095,.16),.52,.3)
RED=mat("Red insulation",(.68,.06,.045),.05,.43)
WHITE=mat("Porcelain",(.83,.83,.76),.05,.4)
INK=mat("Laser engraved white",(.78,.8,.78),0,.55)
GLASS=mat("Dark optical glass",(.028,.10,.13),.49,.16)
PCB=mat("Solder mask",(.025,.19,.12),.03,.52,grain("Solder mask weave",(.025,.19,.12),.012))
CELL=mat("Photovoltaic cell",(.018,.046,.14),.62,.22,grain("Solar silicon",(.018,.046,.14),.012))
LED=mat("Indicator",(.1,.75,.43),.1,.25)
YELLOW=mat("Safety enamel",(.94,.61,.05),.12,.47)

def reset():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

def assign(obj,name,m):
    obj.name=name
    obj.data.materials.append(m)
    return obj

def cube(name,size,loc,m,bevel=.018):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    ob=assign(bpy.context.object,name,m)
    ob.scale=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if bevel:
        b=ob.modifiers.new("Machined edge","BEVEL")
        b.width=min(bevel,min(size)*.35)
        b.segments=3
        ob.modifiers.new("Smooth normals","WEIGHTED_NORMAL")
    return ob

def cyl(name,r,depth,loc,m,axis=(0,0,1),vertices=40):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices,radius=r,depth=depth,location=loc)
    ob=assign(bpy.context.object,name,m)
    ob.rotation_euler=Vector(axis).to_track_quat("Z","Y").to_euler()
    for face in ob.data.polygons:
        face.use_smooth=len(face.vertices)==4
    if depth>.035 and r>.04:
        b=ob.modifiers.new("Turned bevel","BEVEL")
        b.width=min(.008,r*.12,depth*.1)
        b.segments=2
        ob.modifiers.new("Normals","WEIGHTED_NORMAL")
    return ob

def tube(name,a,b,r,m,vertices=24):
    a,b=Vector(a),Vector(b)
    return cyl(name,r,(b-a).length,(a+b)*.5,m,b-a,vertices)

def orb(name,r,loc,m,scale=(1,1,1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48,ring_count=24,radius=r,location=loc)
    ob=assign(bpy.context.object,name,m)
    ob.scale=scale
    for f in ob.data.polygons: f.use_smooth=True
    return ob

def ring(name,r,width,loc,m,axis=(0,0,1)):
    bpy.ops.mesh.primitive_torus_add(major_segments=48,minor_segments=10,major_radius=r,minor_radius=width,location=loc)
    ob=assign(bpy.context.object,name,m)
    ob.rotation_euler=Vector(axis).to_track_quat("Z","Y").to_euler()
    for f in ob.data.polygons: f.use_smooth=True
    return ob

def bolt(loc,r=.035,axis=(0,0,1),m=ALU):
    v=Vector(axis).normalized()
    cyl("Washer",r*1.35,r*.3,loc,STEEL,v,24)
    cyl("Hex socket head",r,r*.65,Vector(loc)+v*r*.43,m,v,6)
    cyl("Socket shadow",r*.43,r*.12,Vector(loc)+v*r*.82,BLACK,v,6)

def cable(name,pts,r,m):
    cu=bpy.data.curves.new(name,"CURVE")
    cu.dimensions="3D"
    cu.bevel_depth=r
    cu.bevel_resolution=2
    cu.resolution_u=12
    sp=cu.splines.new("BEZIER")
    sp.bezier_points.add(len(pts)-1)
    for p,co in zip(sp.bezier_points,pts):
        p.co=co
        p.handle_left_type=p.handle_right_type="AUTO"
    ob=bpy.data.objects.new(name,cu)
    bpy.context.collection.objects.link(ob)
    cu.materials.append(m)
    return ob

def text(name,content,loc,size=.08,m=INK,rot=(0,0,0)):
    cu=bpy.data.curves.new(name,"FONT")
    cu.body=content
    cu.size=size
    cu.extrude=.0004
    cu.align_x="CENTER"
    ob=bpy.data.objects.new(name,cu)
    bpy.context.collection.objects.link(ob)
    ob.location=loc
    ob.rotation_euler=rot
    cu.materials.append(m)
    return ob

def panel(name,center,size,caption):
    x,y,z=center
    w,d,h=size
    cube(name,size,center,BLACK)
    cube("Recessed LCD",(w*.78,d*.12,h*.44),(x,y-d*.51,z+h*.09),GLASS,.008)
    text("Panel numerals",caption,(x,y-d*.58,z+h*.03),min(w*.12,h*.2),LED,(pi/2,0,0))
    for dx in [-w*.25,0,w*.25]:
        cyl("Panel key",h*.10,d*.13,(x+dx,y-d*.52,z-h*.28),ALU,(0,-1,0),20)

def export(name):
    bpy.ops.wm.save_as_mainfile(filepath=str(SRC/f"{name}.blend"),compress=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.convert(target="MESH")
    buckets={}
    for ob in list(bpy.context.scene.objects):
        if ob.type=="MESH" and ob.data.materials:
            buckets.setdefault(ob.data.materials[0].name,[]).append(ob)
    bpy.ops.object.select_all(action="DESELECT")
    for material,items in buckets.items():
        for ob in items: ob.select_set(True)
        bpy.context.view_layer.objects.active=items[0]
        if len(items)>1: bpy.ops.object.join()
        bpy.context.object.name=material
        bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=str(OUT/f"{name}.glb"),export_format="GLB",export_apply=True)
    print("STUDIO_ASSET",name,flush=True)

reset()
orb("Calibrated steel test sphere",.226,(0,0,0),STEEL)
ring("Machined equator",.224,.008,(0,0,0),BLACK)
ring("Inlay",.217,.007,(0,0,.055),BRASS)
for a in range(0,360,60):
    theta=a*pi/180
    axis=(cos(theta),sin(theta),0)
    cyl("Optical fiducial",.031,.016,(.223*cos(theta),.223*sin(theta),0),BLACK,axis,24)
    cyl("Tracking reflector",.021,.009,(.232*cos(theta),.232*sin(theta),0),ALU,axis,24)
cyl("Sensor socket",.065,.017,(0,0,.222),BLACK)
cyl("Sensor cap",.049,.024,(0,0,.234),ALU)
export("studio_probe")

reset()
cube("Release apparatus chassis",(1.3,.88,.13),(0,0,.065),BLACK)
cube("Aluminium topplate",(1.23,.81,.06),(0,0,.16),ALU)
for x in [-.49,.49]:
    for y in [-.29,.29]:
        cube("Vibration isolator",(.16,.16,.055),(x,y,.025),RUBBER,.025)
        bolt((x,y,.195),.037)
for y in [-.23,.23]:
    cube("Gimbal bracket",(.16,.10,.42),(-.18,y,.37),ALU)
    cyl("Pivot disk",.19,.05,(-.18,y,.49),BLACK,(0,1,0))
    cyl("Pivot collar",.13,.055,(-.18,y,.49),BRASS,(0,1,0))
    bolt((-.18,y+(.04 if y>0 else -.04),.49),.049,(0,1 if y>0 else -1,0))
cube("Optical release rail",(.77,.38,.10),(.05,0,.50),BLUE)
for x in [-.26,.31]:
    for y in [-.16,.16]: bolt((x,y,.56),.025)
for y in [-.065,.065]: tube("Launch guide",(-.32,y,.59),(.39,y,.59),.025,ALU)
panel("Controller",(-.40,-.04,.27),(.36,.26,.17),"READY")
text("Model badge","VECTOR / L-01",(.18,-.20,.20),.066,BLACK)
cable("Trigger lead",[(-.42,.08,.30),(-.48,.38,.24),(.15,.40,.24),(.35,.1,.50)],.015,RED)
export("studio_launcher")

reset()
cube("Carriage base",(.77,.65,.10),(0,0,-.18),ALU)
for y in [-.25,.25]:
    cube("Linear bearing",(.68,.15,.17),(0,y,-.24),BLACK)
    for x in [-.22,.22]: bolt((x,y,-.145),.026)
cube("Anodized mass body",(.62,.54,.37),(0,0,.02),BLUE,.035)
cube("Precision mass top",(.63,.55,.075),(0,0,.24),STEEL)
for x in [-.23,.23]:
    for y in [-.20,.20]: bolt((x,y,.287),.037)
for x in [-.32,.32]:
    cyl("Spring attachment",.083,.12,(x,0,.01),BRASS,(1,0,0))
    ring("Eyelet",.046,.012,(x*1.24,0,.01),STEEL,(0,1,0))
panel("Position encoder",(0,-.28,.035),(.38,.08,.18),"ENC")
text("Mass marking","M / 01",(0,.02,.29),.095,BLACK)
for i in range(5):
    cube("Heatsink rib",(.42,.026,.048),(0,.282,-.09+i*.035),BLACK,.003)
export("studio_carriage")

reset()
cube("Granite isolation bed",(6.8,1.08,.18),(0,0,.11),BLACK,.045)
cube("Extruded rail bed",(6.68,.95,.25),(0,0,.32),ALU)
for y in [-.29,.29]:
    cube("CNC guide rail",(6.50,.13,.12),(0,y,.50),STEEL,.009)
    cube("T-slot",(6.49,.044,.023),(0,y,.566),BLACK,.002)
    for x in np.linspace(-3.1,3.1,13): bolt((float(x),y,.565),.025)
for j in range(53):
    x=-3.12+j*.12
    cube("Scale tick",(.009,.092 if j%5==0 else .048,.004),(x,-.44,.46),BLACK,.001)
for x in [-3,-2,-1,0,1,2,3]:
    text("Ruler legend",str(x),(x,-.39,.468),.065,BLACK)
cube("Anchor mounting column",(.28,.72,.68),(-3.18,0,.66),BLUE)
cube("Anchor end plate",(.10,.55,.55),(-3.00,0,.79),ALU)
for y in [-.19,.19]:
    for z in [.62,1.0]: bolt((-2.94,y,z),.04,(1,0,0))
cyl("Spring eye",.081,.14,(-2.94,0,.85),BRASS,(1,0,0))
panel("Encoder controller",(2.55,0,.78),(.64,.48,.33),"0.00")
for x in [-2.9,2.9]:
    for y in [-.4,.4]: cube("Rubber bed foot",(.24,.24,.09),(x,y,.025),RUBBER,.025)
export("studio_rail")

reset()
orb("Polished brass pendulum bob",.248,(0,0,0),BRASS,(1,1,1.06))
ring("Mass seam",.247,.008,(0,0,0),STEEL)
cyl("Rod mount",.067,.11,(0,0,.265),STEEL)
cyl("Threaded locknut",.081,.035,(0,0,.302),ALU,vertices=6)
cyl("Calibration marker",.053,.016,(0,-.244,0),BLACK,(0,-1,0))
export("studio_bob")

reset()
cyl("Bearing outer race",.23,.17,(0,0,0),ALU,(0,1,0))
cyl("Bearing dark seal",.18,.186,(0,0,0),BLACK,(0,1,0))
cyl("Bearing inner race",.11,.21,(0,0,0),STEEL,(0,1,0))
cyl("Pivot shaft",.070,.29,(0,0,0),BRASS,(0,1,0))
for i in range(8):
    a=i*tau/8
    bolt((.194*cos(a),-.10,.194*sin(a)),.018,(0,-1,0))
ring("Angle dial",.25,.012,(0,.10,0),BLUE,(0,1,0))
for i in range(13):
    a=(-90+i*15)*pi/180
    tube("Angle degree mark",(.244*sin(a),-.111,.244*cos(a)),(.222*sin(a),-.111,.222*cos(a)),.006,INK,12)
export("studio_pivot")

reset()
cube("Thermal bench base",(7.0,1.18,.20),(0,0,.12),BLACK,.038)
cube("Ceramic insulation strip",(6.4,.80,.22),(0,0,.33),WHITE)
for x in [-3.14,3.14]:
    cube("Thermal sink mounting block",(.42,.96,.73),(x,0,.54),ALU)
    for y in np.linspace(-.39,.39,8):
        cube("Cooling fins",(.46,.035,.36),(x,float(y),.96),STEEL,.006)
    cyl("Rod clamp collar",.29,.18,(x,0,.69),BLACK,(1,0,0))
    cyl("Rod end",.23,.20,(x,0,.69),COPPER,(1,0,0))
    for y in [-.35,.35]:
        bolt((x,y,.94),.026)
    panel("Coolant controller",(x,.64,.35),(.55,.27,.30),"T")
for x in [-2.4,-1.2,0,1.2,2.4]:
    cyl("Thermocouple socket",.045,.08,(x,.375,.46),BRASS)
    cable("Thermocouple cable",[(x,.38,.49),(x,.51,.65),(x+.10,.62,.56),(x+.15,.57,.32)],.012,RED)
for x in [-2.55,2.55]:
    for y in [-.48,.48]: bolt((x,y,.23),.033)
text("Instrument serial","THERMAL / 30 mm",(0,-.49,.235),.083,INK)
export("studio_thermal")

reset()
cube("Impact platform",(2.10,1.30,.22),(0,0,.10),BLACK,.04)
cube("Rubber impact mat",(1.45,.95,.09),(0,0,.26),RUBBER)
for x in [-.92,.92]:
    for y in [-.50,.50]:
        cube("Extruded T-slot column",(.12,.12,5.55),(x,y,3.0),ALU,.007)
        cube("Column mount",(.27,.25,.18),(x,y,.28),STEEL,.01)
        cube("Slot in profile",(.033,.022,5.30),(x,y-.064,3.0),BLACK,.002)
        bolt((x,y,.39),.038)
for z in [.46,5.73]:
    for y in [-.50,.50]: cube("Cross beam",(2.0,.16,.17),(0,y,z),ALU)
    for x in [-.92,.92]: cube("Cross brace",(.16,1.02,.17),(x,0,z),STEEL)
for h in [1.35,2.65,3.95,5.20]:
    tube("Rear truss",(-.92,.52,h),(.92,.52,h+.50),.038,STEEL)
    cube("Photogate beam",(.24,.13,.10),(-.92,-.5,h),BLACK)
    cyl("Gate optical window",.032,.06,(-.76,-.50,h),GLASS,(1,0,0))
    cube("Photo receiver",(.15,.12,.10),(.92,-.5,h),BLUE)
cube("Release actuator",(.62,.44,.30),(0,0,5.72),BLUE)
for x in [-.23,.23]: bolt((x,0,5.89),.04)
for i in range(11):
    z=.56+i*.49
    cube("Drop scale graduation",(.18,.02,.016),(-.92,-.59,z),INK,.001)
panel("Drop tester controller",(-.63,-.66,.54),(.59,.24,.33),"00.0")
export("studio_drop")

reset()
profile=[(-.39,.035),(-.36,.105),(-.29,.19),(-.19,.235),(.17,.235),(.30,.195),(.42,.105),(.47,.015)]
verts=[]; faces=[]; n=72
for z,r in profile:
    for j in range(n): verts.append((r*cos(j*tau/n),r*sin(j*tau/n),z))
for k in range(len(profile)-1):
    for j in range(n): faces.append((k*n+j,k*n+(j+1)%n,(k+1)*n+(j+1)%n,(k+1)*n+j))
m=bpy.data.meshes.new("Streamlined capsule")
m.from_pydata(verts,[],faces)
ob=bpy.data.objects.new("Lathed aerodynamic shell",m);bpy.context.collection.objects.link(ob);m.materials.append(STEEL)
for f in m.polygons:f.use_smooth=True
for z in [-.19,.17]:
    ring("Body seam",.234,.009,(0,0,z),BLACK)
    for j in range(8):
        a=j*tau/8
        bolt((.238*cos(a),.238*sin(a),z+.026),.016,(cos(a),sin(a),0))
ring("High visibility stripe",.233,.014,(0,0,.02),YELLOW)
cyl("Telemetry port",.091,.035,(0,-.235,-.07),BLACK,(0,-1,0))
cyl("Optical window",.070,.04,(0,-.255,-.07),GLASS,(0,-1,0))
cyl("Base fairing",.093,.08,(0,0,-.37),BLACK)
export("studio_capsule")

reset()
cube("Four-layer PCB",(4.65,1.42,.075),(0,0,0),PCB,.022)
for x in [-2.12,2.12]:
    for y in [-.55,.55]:
        cyl("Gold mounting via",.12,.014,(x,y,.041),GOLD)
        bolt((x,y,.055),.045)
for y in [-.48,.48]:
    cube("Main trace",(3.94,.074,.009),(0,y,.043),COPPER,.002)
for x in [-1.65,-1.11,-.43,.32,1.05,1.65]:
    for y in [-.48,.48]:
        cube("Signal route",(.045,.39,.008),(x,y*.55,.043),COPPER,.001)
for x,pol in [(-1.70,"+"),(1.70,"−")]:
    cube("Terminal block",(.58,.75,.38),(x,0,.24),BLACK)
    for y in [-.22,.22]:
        cube("Terminal recess",(.26,.19,.036),(x,y,.442),BLACK,.004)
        bolt((x,y,.461),.082)
    text("Polarity",pol,(x,-.52,.062),.16,INK)
tube("Resistor lead",(-1.25,0,.14),(-.37,0,.14),.024,ALU)
cyl("Precision resistor",.133,.61,(-.83,0,.18),WHITE,(1,0,0))
for x,c in [(-1.07,RED),(-.97,BLACK),(-.74,BRASS),(-.61,RED)]:
    cyl("Resistor color band",.135,.035,(x,0,.18),c,(1,0,0))
cyl("Aluminium electrolytic housing",.28,.58,(.40,0,.34),BLACK)
cyl("Capacitor aluminium vent",.27,.034,(.40,0,.647),ALU)
for s in [-1,1]:
    ob=cube("Vent cross",(.40,.011,.012),(.40,0,.669),BLACK,.001)
    ob.rotation_euler.z=s*pi/4
text("Cap rating","C1",(.40,0,.681),.09,BLACK)
cube("Polarity stripe",(.045,.52,.018),(.09,.0,.056),INK,.001)
for x in [-.35,-.02,.80,1.11]:
    cube("SMD solder pad",(.23,.18,.013),(x,-.51,.056),GOLD,.002)
    cube("SMD package",(.14,.12,.055),(x,-.51,.088),BLACK,.008)
    for dx in [-.07,.07]: cube("Tin lead",(.028,.12,.013),(x+dx,-.51,.075),ALU,.001)
for x,y in [(-1.3,.45),(-.55,.46),(.72,.46),(1.35,.46)]:
    cyl("Plated test point",.057,.045,(x,y,.073),GOLD)
for x,t in [(-.84,"R1"),(.4,"C1"),(1.02,"TP2")]: text("Silkscreen",t,(x,.29,.052),.095,INK)
text("Silkscreen","PINN / RC NETWORK",(.02,.65,.051),.085,INK)
cable("Red banana lead",[(-1.70,-.29,.24),(-2.1,-.60,.18),(-2.40,-.78,.14),(-2.48,-.98,.14)],.035,RED)
cable("Black banana lead",[(1.70,-.29,.24),(2.1,-.60,.18),(2.40,-.78,.14),(2.48,-.98,.14)],.035,RUBBER)
export("studio_circuit")

reset()
cube("Optical breadboard base",(.81,.66,.16),(0,0,.08),BLACK,.027)
cube("Adjustable stand foot",(.69,.60,.07),(0,0,.19),ALU)
for x in [-.25,.25]:
    for y in [-.21,.21]: bolt((x,y,.238),.035)
cube("T-slot mast",(.20,.25,1.18),(0,0,.83),ALU)
cube("T-slot recess",(.052,.016,1.08),(0,-.132,.83),BLACK,.003)
cube("Height-adjustable clamp",(.41,.44,.24),(0,0,1.43),BLUE)
cyl("String pulley",.14,.33,(0,0,1.43),BRASS,(0,1,0))
for y in [-.18,.18]: ring("Pulley rim",.14,.012,(0,y,1.43),ALU,(0,1,0))
cyl("Lock knob",.072,.20,(0,-.28,1.33),BLACK,(0,1,0),16)
for i in range(8):
    a=i*tau/8; tube("Knob grip",(.07*cos(a),-.38,1.33+.07*sin(a)),(.07*cos(a),-.20,1.33+.07*sin(a)),.006,STEEL,12)
panel("Loadcell readout",(0,-.12,.63),(.40,.23,.22),"TENS")
export("studio_wave")

reset()
cube("Satellite structural frame",(.58,.55,.58),(0,0,0),ALU,.017)
for y in [-.287,.287]:
    cube("Multilayer insulation",(.55,.034,.53),(0,y,0),GOLD)
    for j in range(8):
        ob=cube("Blanket seam",(.007,.039,.47),(-.23+j*.066,y,0),BRASS,.001)
for x in [-.30,.30]:
    cube("Radiator panel",(.035,.50,.52),(x,0,0),WHITE)
    for j in range(8): cube("Radiator stripe",(.041,.044,.47),(x,-.217+j*.06,0),STEEL,.002)
for z in [-.31,.31]:
    cube("End frame",(.63,.59,.065),(0,0,z),BLACK)
    for x in [-.25,.25]:
        for y in [-.23,.23]: bolt((x,y,z+(.037 if z>0 else -.037)),.026,(0,0,1 if z>0 else -1))
for s in [-1,1]:
    tube("Solar hinge",(s*.31,0,0),(s*.57,0,0),.060,STEEL)
    cube("Solar honeycomb",(.94,.57,.055),(s*1.03,0,0),BLACK)
    for x in [-.46,.46]:
        cube("Frame",(.026,.60,.064),(s*1.03+x,0,0),ALU,.002)
    for y in [-.28,.28]: cube("Frame",(.96,.024,.066),(s*1.03,y,0),ALU,.002)
    for i in range(5):
        for j in range(4):
            x=s*1.03+(i-2)*.18;y=(j-1.5)*.135
            cube("Solar cell",(.171,.128,.017),(x,y,.040),CELL,.002)
            for dy in [-.011,.011]: cube("Silver busbar",(.161,.002,.004),(x,y+dy,.050),ALU,.0005)
            for dx in [-.050,0,.050]: cube("Cell finger",(.0018,.122,.003),(x+dx,y,.050),STEEL,.0005)
    for a,b in [((s*.30,-.18,-.16),(s*.64,0,0)),((s*.30,.18,-.16),(s*.64,0,0))]: tube("Deployment strut",a,b,.014,ALU)
    cable("Harness",[(s*.31,0,.10),(s*.42,.07,.15),(s*.55,.08,.05)],.012,RED)
cyl("Dish base",.10,.12,(0,0,.39),STEEL)
verts=[(0,0,.44)];faces=[]; n=64
for i in range(1,9):
    radius=.29*i/8
    for j in range(n):
        a=j*tau/n; verts.append((radius*cos(a),radius*sin(a),.44+.17*(radius/.29)**2))
for j in range(n): faces.append((0,1+j,1+(j+1)%n))
for i in range(7):
    for j in range(n):
        a=1+i*n+j;b=1+i*n+(j+1)%n;faces.append((a,b,b+n,a+n))
mesh=bpy.data.meshes.new("Parabolic reflector");mesh.from_pydata(verts,[],faces)
ob=bpy.data.objects.new("Ka-band dish",mesh);bpy.context.collection.objects.link(ob);mesh.materials.append(ALU)
sol=ob.modifiers.new("Reflector backing","SOLIDIFY");sol.thickness=.012
for f in mesh.polygons:f.use_smooth=True
ring("Reflector rim",.29,.009,(0,0,.61),ALU)
for a in [0,tau/3,2*tau/3]:
    tube("Feed strut",(.275*cos(a),.275*sin(a),.60),(0,0,.73),.013,BLACK)
cyl("RF feed",.042,.10,(0,0,.72),GOLD)
for x in [-.19,.19]:
    for y in [-.19,.19]:
        cyl("Thruster bell",.066,.11,(x,y,-.39),STEEL)
        cyl("Thruster nozzle",.045,.012,(x,y,-.451),BLACK)
tube("Telemetry mast",(-.25,.23,.30),(-.42,.42,.67),.015,STEEL)
export("studio_satellite")

reset()
h,w=512,1024
yy,xx=np.mgrid[0:h,0:w];lon=xx/w*tau;lat=yy/h*pi-pi/2
noise=np.zeros((h,w))
for k in range(1,9):
    noise+=np.sin(lon*k*2+np.sin(lat*k*1.8+RNG.uniform(0,tau))*1.7+RNG.uniform(0,tau))*np.cos(lat*k*2+RNG.uniform(0,tau))/(k**1.45)
land=noise>.20
ocean=np.stack((.035+.026*np.cos(lat),.15+.055*np.cos(lat),.27+.08*np.cos(lat)),axis=2)
soil=np.stack((.16+.17*np.clip(noise,0,1),.24+.15*np.clip(noise,0,1),.105+.055*np.clip(noise,0,1)),axis=2)
rgb=np.where(land[:,:,None],soil,ocean)
ice=np.clip((abs(lat)-1.15)*3.2,0,1)
rgb=rgb*(1-ice[:,:,None])+.83*ice[:,:,None]
cloud=np.clip((np.sin(lon*11+np.sin(lat*13)*3)+np.sin(lon*23-lat*18)+np.cos(lat*27+lon*8)-1.8)*.35,0,.55)
rgb=rgb*(1-cloud[:,:,None])+.84*cloud[:,:,None]
PLANET=mat("Illustrative planetary surface",(.12,.32,.45),.05,.66,image("Planetary procedural atlas",rgb))
orb("Illustrative central body",.68,(0,0,0),PLANET)
export("studio_planet")
