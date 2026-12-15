from pathlib import Path
exec((Path(__file__).parent/"build_studio_assets.py").read_text().split("\nreset()")[0])

WOOD=mat("Varnished hardwood",(.51,.24,.082),.0,.33,grain("Walnut grain",(.51,.24,.082),.04))
ORANGE=mat("Orange pebbled basketball leather",(.71,.21,.034),0,.64,grain("Basketball pebble",(.71,.21,.034),.07))
COURT=mat("Court maple",(.63,.43,.25),0,.39,grain("Maple",(.63,.43,.25),.021))
FABRIC=mat("Ripstop nylon red",(.77,.09,.055),0,.76,grain("Nylon",(.77,.09,.055),.022))
FABRIC2=mat("Ripstop nylon gold",(.95,.63,.08),0,.68)
SUIT=mat("Flight suit textile",(.04,.20,.34),0,.73)
SKIN=mat("Helmet visor dark",(.035,.045,.061),.6,.21)

reset()
orb("Leather ball",.226,(0,0,0),ORANGE)
for axis in [(1,0,0),(0,1,0),(0,0,1)]:
    ring("Recessed black seam",.225,.006,(0,0,0),RUBBER,axis)
for phase in [0,pi]:
    pts=[]
    for i in range(65):
        a=i*tau/64
        lat=.55*sin(a+phase)
        pts.append((.226*cos(lat)*cos(a),.226*cos(lat)*sin(a),.226*sin(lat)))
    cable("Curved panel seam",pts,.004,RUBBER)
export("research_basketball")

reset()
cube("Hoop support foot",(.9,.66,.14),(1.1,0,.07),BLUE)
tube("Steel stanchion",(1.1,0,.14),(1.1,0,2.8),.075,STEEL)
tube("Cantilever",(1.1,0,2.8),(.12,0,3.25),.061,STEEL)
cube("Backboard",(.08,1.48,.99),(.025,0,3.32),WHITE,.017)
for y in [-.39,.39]: cube("Painted target vertical",(.012,.025,.42),(-.022,y,3.28),BLUE,.002)
for z in [3.07,3.49]: cube("Painted target horizontal",(.012,.78,.025),(-.022,0,z),BLUE,.002)
ring("Orange steel rim",.24,.024,(-.34,0,3.05),RED)
tube("Rim plate",(-.10,0,3.05),(.0,0,3.05),.045,RED)
for i in range(12):
    a=i*tau/12
    b=a+tau/24
    p1=(-.34+.24*cos(a),.24*sin(a),3.04)
    p2=(-.34+.18*cos(b),.18*sin(b),2.80)
    p3=(-.34+.13*cos(a),.13*sin(a),2.58)
    cable("Nylon net",[p1,p2,p3],.007,WHITE)
    q2=(-.34+.18*cos(a-tau/24),.18*sin(a-tau/24),2.80)
    cable("Nylon net",[p1,q2,p3],.007,WHITE)
export("research_hoop")

reset()
ring("Tire sidewall",.40,.135,(0,0,0),RUBBER,(0,1,0))
for i in range(45):
    a=i*tau/45
    ob=cube("Tread block",(.09,.28,.08),(.52*cos(a),0,.52*sin(a)),BLACK,.008)
    ob.rotation_euler.y=-a
cyl("Alloy wheel barrel",.39,.28,(0,0,0),ALU,(0,1,0))
cyl("Brake rotor",.30,.05,(0,-.18,0),STEEL,(0,1,0))
for i in range(10):
    a=i*tau/10
    tube("Spoke",(.09*cos(a),-.22,.09*sin(a)),(.345*cos(a),-.22,.345*sin(a)),.034,BLACK)
for i in range(5):
    a=i*tau/5
    bolt((.12*cos(a),-.25,.12*sin(a)),.032,(0,-1,0))
cyl("Hub",.105,.10,(0,-.23,0),ALU,(0,1,0))
cube("Brake caliper",(.18,.14,.29),(.29,-.17,.04),RED,.028)
export("research_wheel")

reset()
cube("Chassis section",(3.8,.65,.25),(0,0,.28),STEEL)
cube("Powertrain frame",(2.3,.49,.17),(0,0,.53),BLACK)
for x in [-1.5,1.5]:
    for y in [-.27,.27]: bolt((x,y,.43),.046)
cube("Body floor", (3.9,1.5,.24),(0,.55,.72),BLUE,.06)
cube("Fender arch center",(.7,.70,.18),(0,-.38,1.2),BLUE,.06)
for sign in [-1,1]:
    tube("Control arm",(.0,0,.25),(sign*.9,-.24,.0),.075,STEEL)
    tube("Diagonal brace",(sign*.9,-.24,.0),(sign*1.3,.26,.35),.055,BLACK)
export("research_chassis")

reset()
cube("Clock plinth",(1.35,.57,.17),(0,0,.09),WOOD)
cube("Clock timber back",(1.04,.07,3.25),(0,.26,1.76),WOOD)
for x in [-.54,.54]:
    cube("Clock column",(.115,.50,3.2),(x,0,1.72),WOOD)
    for z in [.23,2.7]: cube("Column molding",(.18,.56,.10),(x,0,z),WOOD)
cube("Cornice",(1.40,.70,.16),(0,0,3.36),WOOD)
cube("Top cap",(1.16,.59,.12),(0,0,3.47),WOOD)
cyl("Clock face",.45,.072,(0,-.29,2.83),WHITE,(0,1,0))
ring("Brass dial bezel",.45,.025,(0,-.34,2.83),BRASS,(0,1,0))
for i in range(60):
    a=i*tau/60
    r1=.38 if i%5==0 else .405
    tube("Minute tick",(r1*sin(a),-.34,2.83+r1*cos(a)),(.43*sin(a),-.34,2.83+.43*cos(a)),.009 if i%5==0 else .004,BLACK,12)
for i in range(1,13):
    a=i*tau/12
    text("Roman-style dial",str(i),(.32*sin(a),-.349,2.83+.32*cos(a)),.078,BLACK,(pi/2,0,0))
tube("Hour hand",(0,-.36,2.83),(.17,-.36,2.96),.016,BLACK)
tube("Minute hand",(0,-.37,2.83),(-.12,-.37,2.54),.012,BLACK)
cyl("Hand spindle",.039,.035,(0,-.39,2.83),BRASS,(0,1,0))
for x in [-.33,.33]:
    cyl("Clock weight",.07,.36,(x,.035,1.36),BRASS)
    tube("Weight wire",(x,.035,1.54),(x,.035,2.27),.007,STEEL)
export("research_clock")

reset()
orb("Helmet",.17,(0,0,.25),WHITE,(.91,1.03,1))
orb("Visor",.132,(0,-.10,.25),SKIN,(1,.6,.7))
orb("Flight suit torso",.25,(0,0,-.04),SUIT,(.75,.62,1.2))
cube("Parachute backpack",(.32,.15,.37),(0,.15,-.04),RUBBER,.06)
for side in [-1,1]:
    tube("Upper arm",(side*.15,0,.13),(side*.29,0,.16),.071,SUIT)
    tube("Forearm",(side*.29,0,.16),(side*.32,-.01,.37),.06,SUIT)
    orb("Glove",.065,(side*.32,-.01,.39),BLACK)
    tube("Upper leg",(side*.09,0,-.23),(side*.12,-.02,-.43),.084,SUIT)
    tube("Lower leg",(side*.12,-.02,-.43),(side*.15,.06,-.69),.067,SUIT)
    orb("Flight boot",.095,(side*.15,-.03,-.73),BLACK,(.72,1.4,.65))
    cable("Harness shoulder strap",[(side*.12,.10,.14),(side*.12,-.15,.1),(side*.10,-.13,-.18)],.022,BLACK)
    for i in range(5):
        x=side*(.12+.14*i)
        tube("Suspension line",(side*.31,0,.38),(x,.14,1.27),.009,WHITE,12)
verts=[];faces=[];n=40
for i in range(n+1):
    x=(i/n*2-1)*.9
    for j in range(9):
        y=(j/8*2-1)*.35
        z=1.31+.32*(1-(x/.9)**2)+.10*(1-(y/.35)**2)
        verts.append((x,y,z))
for i in range(n):
    for j in range(8): faces.append((i*9+j,(i+1)*9+j,(i+1)*9+j+1,i*9+j+1))
me=bpy.data.meshes.new("Ram air canopy");me.from_pydata(verts,[],faces)
ob=bpy.data.objects.new("Open ram-air parachute",me);bpy.context.collection.objects.link(ob)
me.materials.append(FABRIC);me.materials.append(FABRIC2)
for f in me.polygons: f.material_index=(f.index//32)%2;f.use_smooth=True
ob.modifiers.new("Fabric thickness","SOLIDIFY").thickness=.024
for i in range(11):
    x=(i/10*2-1)*.9
    cable("Cell seam",[(x,y,1.31+.32*(1-(x/.9)**2)+.10*(1-(y/.35)**2)+.016) for y in [-.35,0,.35]],.009,WHITE)
export("research_parachute")

reset()
orb("Guitar lower bout",.90,(-3.05,0,.20),WOOD,(1.05,.82,.20))
orb("Guitar upper bout",.75,(-2.2,0,.20),WOOD,(1,.72,.23))
cube("Maple neck",(4.7,.37,.19),(.1,0,.26),WOOD,.035)
cube("Rosewood fretboard",(4.6,.34,.055),(.1,0,.39),BLACK,.009)
for i in range(24):
    x=-2.1+4.4*(1-2**(-i/12))/(1-2**(-23/12))
    cube("Nickel fret",(.022,.36,.027),(x,0,.435),ALU,.005)
for x in [-2.8,-2.5]:
    cube("Humbucker pickup",(.23,.58,.085),(x,0,.41),BLACK,.012)
    for j in range(6): cyl("Pickup pole",.024,.026,(x,-.22+j*.088,.466),ALU,vertices=16)
cube("Bridge",(.17,.68,.11),(-3.25,0,.41),STEEL)
cube("Headstock",(.68,.65,.15),(2.88,0,.26),WOOD,.045)
for i in range(6):
    y=(-1 if i%2 else 1)*.32
    x=2.6+(i//2)*.20
    cyl("Tuning post",.035,.12,(x,y,.37),STEEL)
    orb("Tuning key",.10,(x,y*1.34,.31),ALU,(.8,.5,.65))
    tube("Static string",(-3.25,-.22+i*.088,.51),(2.8,-.22+i*.088,.51),.007,STEEL)
for x,y in [(-2.8,-.58),(-3.1,-.57),(-3.4,-.45)]:
    cyl("Control knob",.095,.08,(x,y,.37),BLACK)
    cyl("Knob top",.087,.014,(x,y,.42),ALU)
export("research_guitar")

reset()
cube("Digital multimeter housing",(.88,.48,.27),(0,0,0),YELLOW,.055)
cube("Meter front panel",(.78,.08,.20),(0,-.25,0),BLACK,.018)
cube("Meter LCD",(.44,.025,.10),(0,-.303,.043),GLASS,.008)
cyl("Selector knob",.105,.045,(0,-.305,-.06),RUBBER,(0,-1,0))
for x in [-.22,.22]:
    cyl("Meter probe connector",.035,.04,(x,-.285,-.07),RED if x>0 else BLACK,(0,-1,0))
export("research_multimeter")

reset()
for x in [-1.3,-.9,-.5,-.1,.3,.7,1.1]:
    tube("ISS aluminum truss",(x,0,0),(x+.4,0,0),.052,ALU)
    for sign in [-1,1]:
        tube("Truss lattice diagonal",(x,sign*.12,.12),(x+.4,0,-.12),.027,STEEL)
        tube("Truss upper rail",(x,sign*.12,.12),(x+.4,sign*.12,.12),.026,ALU)
for y in [-.5,0,.5,1.0]:
    cyl("Pressurised laboratory module",.17,.46,(0,y,0),WHITE,(0,1,0))
    for sign in [-1,1]: ring("Module end collar",.165,.018,(0,y+sign*.20,0),ALU,(0,1,0))
    for x in [-.13,.13]: cube("External handrail",(.025,.24,.025),(x,y,.13),YELLOW,.003)
for x in [-.96,.96]:
    for sign in [-1,1]:
        for offset in [-.17,.17]:
            y=sign*.81
            cube("Solar array panel",(.30,1.34,.035),(x+offset,y,.03),CELL,.003)
            for j in range(13):
                cube("Solar cell busbar",(.28,.007,.006),(x+offset,y-.62+j*.10,.052),GOLD,.001)
            for k in [-.10,0,.10]: cube("Solar cell division",(.006,1.32,.006),(x+offset+k,y,.052),STEEL,.001)
            tube("Panel spar",(x+offset,0,.04),(x+offset,sign*1.5,.04),.021,ALU)
for x in [-.33,.33]:
    cube("Heat rejection radiator",(.24,.68,.04),(x,-.55,.13),WHITE)
    for i in range(6): cube("Radiator channel",(.22,.012,.004),(x,-.8+i*.10,.155),ALU,.001)
cyl("Docking adapter",.12,.20,(0,1.32,0),ALU,(0,1,0))
orb("Cupola window housing",.11,(0,.5,-.19),GLASS)
export("research_iss")
