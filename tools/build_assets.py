import bpy
from pathlib import Path
from math import pi
import numpy as np

out=Path(__file__).resolve().parents[1]/"frontend"/"assets"
out.mkdir(parents=True,exist_ok=True)
source=Path(__file__).resolve().parents[1]/"assets_source"
source.mkdir(exist_ok=True)


def mat(name,color,metallic,roughness):
    m=bpy.data.materials.new(name)
    m.diffuse_color=(*color,1)
    m.use_nodes=True
    node=m.node_tree.nodes.get("Principled BSDF")
    node.inputs["Base Color"].default_value=(*color,1)
    node.inputs["Metallic"].default_value=metallic
    node.inputs["Roughness"].default_value=roughness
    return m


def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)


def apply(obj,material,name):
    obj.name=name
    obj.data.materials.append(material)
    return obj


def sphere(radius,loc,material,name):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40,ring_count=20,radius=radius,location=loc)
    obj=apply(bpy.context.object,material,name)
    for face in obj.data.polygons:
        face.use_smooth=True
    return obj


def torus(major,minor,loc,rot,material,name):
    bpy.ops.mesh.primitive_torus_add(major_segments=48,minor_segments=12,location=loc,rotation=rot,major_radius=major,minor_radius=minor)
    return apply(bpy.context.object,material,name)


def cube(size,loc,material,name,bevel=.035):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    obj=apply(bpy.context.object,material,name)
    obj.scale=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=obj.modifiers.new("Machined edges","BEVEL")
    mod.width=bevel
    mod.segments=3
    obj.modifiers.new("Normals","WEIGHTED_NORMAL")
    return obj


def export(name):
    bpy.ops.export_scene.gltf(filepath=str(out/f"{name}.glb"),export_format="GLB",export_apply=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(source/f"{name}.blend"))


steel=mat("Brushed titanium",(.35,.49,.61),.85,.27)
black=mat("Graphite ceramic",(.025,.042,.065),.35,.38)
silver=mat("Polished flange",(.64,.76,.85),.9,.17)
rng=np.random.default_rng(42)
w,h=512,256
x=np.linspace(0,1,w)
grain=.035*rng.normal(size=(h,1))+.018*rng.normal(size=(h,w))+.02*np.sin(x*2*np.pi*65)[None,:]
rgb=np.clip(np.array([.37,.49,.61])[None,None,:]+grain[:,:,None],0,1)
rgba=np.concatenate([rgb,np.ones((h,w,1))],axis=-1).astype(np.float32)
texture=bpy.data.images.new("Brushed titanium calibrated grain",width=w,height=h,alpha=True)
texture.pixels.foreach_set(rgba.ravel())
texture.pack()
tex_node=steel.node_tree.nodes.new("ShaderNodeTexImage")
tex_node.image=texture
steel.node_tree.links.new(tex_node.outputs["Color"],steel.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
clear()
sphere(.21,(0,0,0),steel,"Probe shell")
torus(.197,.018,(0,0,0),(0,0,0),black,"Equatorial groove")
torus(.197,.012,(0,0,0),(pi/2,0,0),silver,"Vertical retaining ring")
sphere(.064,(0,0,.205),silver,"Sensor cap")
export("probe")
clear()
cube((.6,.49,.42),(0,0,0),steel,"Calibrated mass")
cube((.51,.50,.31),(0,0,0),black,"Recessed housing",.025)
cube((.62,.52,.07),(0,0,.18),silver,"Top plate",.015)
cube((.62,.50,.06),(0,0,-.18),silver,"Base plate",.015)
for x in [-.21,.21]:
    for y in [-.18,.18]:
        sphere(.047,(x,y,.22),silver,"Bolt")
export("instrument")

def cylinder(radius,depth,loc,material,name,rotation=(0,0,0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48,radius=radius,depth=depth,location=loc,rotation=rotation)
    obj=apply(bpy.context.object,material,name)
    mod=obj.modifiers.new("Turned edge","BEVEL")
    mod.width=.012
    mod.segments=2
    for face in obj.data.polygons: face.use_smooth=True
    return obj

gold=mat("Anodized brass",(.78,.47,.12),.86,.24)
solar=mat("Photovoltaic silicon",(.035,.12,.34),.68,.22)
teal=mat("Insulating laminate",(.025,.24,.22),.25,.48)
red=mat("Polymer red",(.7,.08,.045),.12,.32)
white=mat("Ceramic ivory",(.7,.76,.73),.08,.32)
clear()
cube((.55,.48,.55),(0,0,0),black,"Satellite chassis")
for z in [-.28,.28]:
    cube((.61,.54,.09),(0,0,z),gold,"Gold thermal shielding",.016)
for s in [-1,1]:
    cube((.18,.09,.075),(s*.36,0,0),silver,"Boom",.01)
    cube((.78,.56,.04),(s*.84,0,0),black,"Solar backing",.008)
    for i in range(4):
        for j in range(3):
            cube((.169,.155,.015),(s*.84+(i-1.5)*.181,(j-1)*.168,.027),solar,"PV cell",.003)
    for y in [-.27,.27]:
        cube((.78,.022,.045),(s*.84,y,0),silver,"Panel frame",.005)
cylinder(.155,.07,(0,0,.36),silver,"Dish support")
torus(.16,.023,(0,0,.41),(0,0,0),silver,"Antenna ring")
cylinder(.025,.30,(0,0,.48),gold,"Antenna feed")
export("satellite")

clear()
cylinder(.22,.60,(0,0,0),steel,"Aerodynamic capsule")
sphere(.22,(0,0,.30),steel,"Upper dome")
sphere(.22,(0,0,-.30),black,"Lower bumper")
for z in [-.24,.24]:
    torus(.224,.027,(0,0,z),(0,0,0),gold,"Machined ring")
cylinder(.105,.04,(0,-.21,0),black,"Optical window",(pi/2,0,0))
cylinder(.075,.05,(0,-.24,0),solar,"Lens",(pi/2,0,0))
for j in range(8):
    from math import cos,sin
    cylinder(.018,.06,(.19*cos(j*pi/4),.19*sin(j*pi/4),.36),silver,"Fastener")
export("capsule")

clear()
cube((4.4,1.25,.12),(0,0,0),teal,"Circuit FR4 board",.035)
for x in [-2.02,2.02]:
    for y in [-.49,.49]:
        cylinder(.09,.08,(x,y,.085),gold,"Mounting pad")
        cylinder(.04,.10,(x,y,.11),black,"Screw")
for x in [-1.62,1.52]:
    cube((.5,.74,.42),(x,0,.28),black,"Terminal block")
    for y in [-.22,.22]:
        cylinder(.10,.05,(x,y,.52),silver,"Terminal screw")
cylinder(.15,.65,(-.75,0,.22),white,"Precision resistor",(0,pi/2,0))
for x,col in [(-.96,red),(-.82,black),(-.68,gold),(-.53,red)]:
    cylinder(.155,.048,(x,0,.22),col,"Resistor code",(0,pi/2,0))
cylinder(.27,.58,(.48,0,.34),black,"Electrolytic capacitor")
cylinder(.25,.025,(.48,0,.64),silver,"Cap vent")
cube((.12,.025,.008),(.48,0,.66),black,"Vent cut",.001)
cube((.025,.12,.008),(.48,0,.66),black,"Vent cut",.001)
for y in [-.36,.36]:
    cube((3.65,.061,.016),(0,y,.075),gold,"Copper trace",.005)
for x in [-1.5,-.75,.48,1.5]:
    cube((.055,.37,.02),(x,.18,.08),gold,"Copper branch",.005)
for x in [-.45,-.18,.1,.88]:
    cube((.13,.23,.10),(x,-.46,.12),black,"SMD chip",.012)
export("circuit_board")

clear()
cube((.75,.65,.14),(0,0,0),steel,"Base")
for x in [-.25,.25]:
    for y in [-.2,.2]:
        cylinder(.052,.06,(x,y,.10),silver,"Mount bolt")
cube((.26,.38,1.36),(0,0,.76),black,"Instrument post",.045)
cube((.43,.5,.30),(0,0,1.43),steel,"Tensioner head")
cylinder(.14,.36,(0,0,1.43),gold,"String roller",(0,pi/2,0))
torus(.125,.019,(0,0,1.43),(0,pi/2,0),silver,"Roller flange")
export("wave_fixture")
