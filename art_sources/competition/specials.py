"""Hovercraft hull, canopy and articulated propulsion. Dimensions are unscaled model metres."""
from math import cos, exp, pi, sin
import numpy as np
from mesh import mix, samples


def hover(b):
    # A jet-ski-like planing bow expands into two integrated aft sponsons.
    sections=[(-2.17,.175,.50),(-2.07,.405,.57),(-1.83,.65,.67),(-1.43,.83,.74),(-.82,.946,.79),
              (-.16,1.015,.82),(.58,1.065,.81),(1.23,1.08,.76),(1.75,1.00,.67),(2.03,.79,.59),(2.10,.60,.56)]
    z,w,h=np.array(sections).T
    stations=samples(b.resolution(58,100),z[0],z[-1])
    def width(v): return np.interp(v,z,w)
    def height(v): return np.interp(v,z,h)
    def deck(u,v):
        return np.array((u*width(v),height(v)-.085*u*u+.025*exp(-((abs(u)-.76)/.11)**2),v))
    seams = [-1.31, -.95, -.59, .03, .40, .77, 1.14, 1.51]
    bay_edges = [z[0], *seams, z[-1]]
    def skirt_radius(v, t):
        crown = sin(pi*t)
        # Each inflated bay meets the curved binding on its pinched edge.
        # Both tiers sample one broad fold per bay, including the end joins.
        station = v - .032*crown
        bay = np.interp(station, bay_edges, range(len(bay_edges)))
        fullness = .5 - .5*cos(2*pi*bay)
        return width(v)*(.90 + .116*crown) + .012*crown*crown*(2*fullness - 1)
    b.patch("body",deck,samples(36,-1,1),stations,(0,1,0))
    for s in [-1,1]:
        def skirt(v,t):
            rad=skirt_radius(v,t)
            bottom=.13+.045*(abs(v)/2.16)**3
            return np.array((s*rad,mix(bottom,height(v)-.087,t),v))
        b.patch("rubber",skirt,stations,samples(10),(s,0,0))
        b.patch("accent",lambda v,t:mix(deck(s,v),skirt(v,1),t),stations,[0,.5,1],(s,0,0))
        b.tube("accent",[skirt(v,.91)+[s*.005,0,0] for v in stations],.012,7)
        p=[deck(s*.845,v)+[0,.006,0] for v in stations[3:-3]]
        b.tube("graphite",p,.012,8)
        for v in seams:
            b.tube("liner",[skirt(v+.032*sin(pi*t),t)+[s*.009,0,0] for t in samples(9,.15,.82)],.009,6)
        b.tube("alloy",[deck(s*.89,v)+[0,.026,0] for v in samples(10,-.35,.27)],.013,8)
    for end,v in [(-1,z[0]),(1,z[-1])]:
        def end_wall(u,t):
            radial=skirt_radius(v,t)
            y=mix(.13+.045*(abs(v)/2.16)**3,height(v)-.087,t)
            return np.array((u*radial,y,v+end*.063*(1-u*u)*sin(pi*t)))
        b.patch("rubber",end_wall,samples(13,-1,1),samples(10),(0,0,end))
        b.patch("body",lambda u,t:mix(end_wall(u,1),deck(u,v),t),samples(20,-1,1),[0,1],(0,1,end))
        for s in [-1,1]:
            b.tube("liner",[end_wall(s*.83,t)+[0,0,end*.006] for t in samples(8,.13,.87)],.012,7)
        if end==1:
            b.marking(11,lambda u,t:end_wall(mix(-.41,.41,u),mix(.82,.51,t))+[0,0,.011],(0,0,1))
            for s in [-1,1]:
                b.tube("brake",[end_wall(s*u,.86)+[0,0,.012] for u in samples(6,.57,.85)],.013,8)
    b.loft("underside",[(v,0,.156,width(v)*.91,.038) for v in stations],.45,24)
    # Wraparound pressure canopy, split along a painted spine and a trailing roll hoop.
    canopy=[(-1.37,.035,.80,.029),(-1.22,.19,.842,.094),(-.92,.324,.90,.18),(-.44,.402,.94,.282),
            (-.07,.422,.949,.319),(.31,.401,.933,.275),(.53,.319,.898,.203),(.71,.142,.842,.082),(.75,.046,.81,.034)]
    cz,cw,cy,ch=np.array(canopy).T
    def cockpit(a,v):
        width_at=np.interp(v,cz,cw)
        floor=height(v)-.014
        return np.array((sin(a)*width_at, floor+(np.interp(v,cz,cy+ch)-floor)*cos(a)**.78,v))
    for a,c,role in [(-1.5707,-1.39,"graphite"),(-1.39,-.073,"glass"),(-.073,.073,"accent"),(.073,1.39,"glass"),(1.39,1.5707,"graphite")]:
        for lo,hi,mat in [(cz[0],-.96,role),(-.96,-.938,"graphite"),(-.938,.31,role),(.31,.345,"accent"),(.345,cz[-1],role)]:
            b.patch(mat,cockpit,samples(12,a,c),np.unique(np.r_[samples(18,lo,hi),cz[(cz>lo)&(cz<hi)]]),(sin((a+c)/2),cos((a+c)/2),0))
    for s in [-1,1]:
        # Open service grilles lie on either side of the pressure canopy.
        for v in samples(6,-.75,-.42):
            b.tube("grille",[deck(s*u,v+.061*u)+[0,.004,0] for u in samples(5,.54,.77)],.009,6)
        b.marking(8,lambda u,v:deck(s*mix(.62,.84,u) if s<0 else s*mix(.84,.62,u),mix(.79,.22,v))+[0,.006,0],(0,1,0))
        for u in [.55,.69]:
            b.beam("wheelmetal",(s*u,.72,.67),(s*(.52+(u-.62)*2),.91,1.18),.039,.055)
        b.group="Rudder"+("Left" if s<0 else "Right")
        b.loft("accent",[(-.03,0,0,.021,.18),(.07,0,.005,.028,.186),(.215,0,.046,.015,.14),(.243,0,.048,.007,.126)],.72,20)
        b.group="rims_stock"
        center=np.array([s*.52,1.03,1.25])
        # Flared inlet, rolled lip and dark inner sleeve are separate finishes.
        b.lathe("body",center,(0,0,1),[(-.284,.300),(-.29,.334),(-.252,.368),(-.16,.376),(.08,.342),(.19,.317),(.238,.318),(.247,.303)],b.resolution(44,72))
        b.lathe("graphite",center,(0,0,1),[(.247,.303),(.214,.287),(-.139,.284),(-.253,.289),(-.284,.30)],48)
        for i in range(5):
            a=i*2*pi/5+.18
            b.tube("iron",[center+np.array([cos(a)*r,sin(a)*r,-.245+.044*(1-r/.30)]) for r in [.037,.16,.293]],.006,6)
        b.group="Fan"+("Left" if s<0 else "Right")
        b.lathe("wheelmetal",np.zeros(3),(0,0,1),[(-.135,.001),(-.115,.050),(-.07,.069),(.041,.068),(.06,.034)],32)
        for i in range(7):
            a=i*2*pi/7
            def blade(t,v):
                r=.058+.219*t
                angle=a+s*(.46*t+.20*v)
                return np.array((r*cos(angle),r*sin(angle),.048*v*(.4+.6*t)-.042*t))
            b.patch("alloy",blade,samples(9),samples(4,-1,1),(0,0,-1))
            b.patch("wheelmetal",lambda t,v:blade(t,v)+[0,0,.005],samples(9),samples(4,-1,1),(0,0,1))
        b.group="Chassis"
        b.box("brake",(s*.54,.523,2.101),(.17,.036,.015),.007)
        b.tube("lamp",[deck(s*u,v)+[0,.012,-.014] for u,v in [(.53,-1.94),(.67,-1.855),(.75,-1.75)]],.012,8)
    b.group="hood_stock"
    for s in [-1,1]:
        b.loft("accent",[(v,s*u*width(v),deck(s*u,v)[1]+.007,w,.011) for v,u,w in
               [(-1.96,.45,.012),(-1.73,.49,.045),(-1.34,.57,.054),(-1.08,.61,.013)]],.65,20)
    b.group="body_stock"
    for s in [-1,1]:
        b.loft("body",[(v,s*width(v)*.92,height(v)-.119,w,h) for v,w,h in
               [(-1.52,.035,.025),(-1.11,.092,.054),(-.45,.117,.061),(.58,.108,.067),(1.56,.048,.032)]],.56,28)
    b.group="aero_stock"
    for s in [-1,1]:
        b.beam("iron",(s*.67,.65,1.68),(s*.68,.87,1.85),.038,.074)
    b.loft("accent",[(1.74,0,.867,.74,.012),(1.80,0,.878,.78,.026),(1.97,0,.906,.72,.014)],.42)
    b.group="Chassis"
