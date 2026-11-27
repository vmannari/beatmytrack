"""Bake the five original trackside outcrops. Run with Python and NumPy."""
from stone_meshing import triangulate, simplify
from pathlib import Path
import numpy as np

DEST = Path(__file__).resolve().parents[2] / "game/assets/scenery/outcrops.tres"


def blend(a, b, width):
    """Smooth union of neighbouring stone masses."""
    return np.minimum(a, b) - np.maximum(width - np.abs(a - b), 0.0)**2 / (4 * width)


def block(p, center, radii, yaw, seed, rake=0.0, exponent=3.6):
    """Weathered block with an asymmetric shoulder, a dip and two fracture planes."""
    dx, dy, dz = (p[i] - center[i] for i in range(3))
    c, s = np.cos(yaw), np.sin(yaw)
    x = (c * dx - s * dz) / radii[0]
    z = (s * dx + c * dz) / radii[2]
    y = dy / radii[1] - rake*x
    x = x + (0.08*np.sin(seed) + 0.10*z)*y
    z = z + 0.09*np.sin(1.8*seed)*x + 0.05*y
    rim = (np.abs(x)**exponent + np.abs(y)**exponent + np.abs(z)**exponent)**(1/exponent) - 1
    cheek = 0.66*x + 0.65*y + 0.37*z - (0.92 + 0.09*np.sin(seed))
    heel = -0.45*x + 0.70*y - 0.55*z - 0.97
    shape = -blend(-rim, -cheek, 0.08)
    shape = -blend(-shape, -heel, 0.08)
    shape = -blend(-shape, -(0.64*x-0.23*y-0.70*z-0.99), 0.07)
    weather = (0.037*np.sin(3.4*x + 1.7*y + seed)*np.cos(2.8*z - 1.4*y)
               + 0.014*np.sin(6.0*x - 4*y + 2*z + seed))
    return (shape + weather)*min(radii)


def cliff(p):
    x, y, z = p
    # A recessed bed pinches out towards the ends instead of wrapping the
    # entire ridge. The back face carries a different, shallower exposure.
    dip = y - 0.16*x + 0.14*z + 0.12*np.sin(x*1.8+z)
    bed = np.exp(-((dip-1.32)/0.17)**2) * np.exp(-((x+0.6)/2.7)**2)
    front = z - bed*0.21*np.clip(-z,0,1)
    q = (x, y, front)
    masses = [
        ((-3.09,0.60,-0.05),(1.02,1.12,1.02),-0.22,2,0.27),
        ((-2.00,1.04, 0.24),(1.17,1.64,1.08), 0.12,3,0.19),
        ((-0.71,1.41, 0.11),(1.29,1.76,1.22),-0.08,6,0.24),
        (( 0.76,1.66, 0.03),(1.12,2.00,1.19),-0.18,4,-0.12),
        (( 2.26,1.05, 0.16),(1.21,1.59,1.06), 0.21,8,-0.34),
        (( 3.37,0.43,-0.01),(0.79,0.91,0.81),-0.20,5,-0.28),
    ]
    field = block(q,*masses[0],exponent=5.4)
    for mass in masses[1:]:
        field = blend(field,block(q,*mass,exponent=5.4),0.075)
    # Step the two faces back along oblique beds. Broad benches and narrow
    # undercuts stop at different joints on each side of the outcrop.
    for level,xc,zc,span,reach,direction in [
        (2.45,-0.42,0.78,2.5,0.37,1), (1.17,1.15,0.96,2.0,0.33,1),
        (1.92,-0.75,-0.86,2.65,0.46,-1), (0.86,1.34,-1.02,1.73,0.38,-1)]:
        h = y-level-0.17*x+0.085*np.sin(x*2.5+z)
        inner = direction*(z-zc)+reach-0.09*x
        ledge = np.maximum.reduce(np.broadcast_arrays(-inner,-h,abs(x-xc)-span))
        field = -blend(-field,ledge,0.052)
    # Two open joints die out into the core. Tapering their width leaves
    # a divider at the foot and avoids disconnected slivers.
    for offset, tilt, depth in [(-1.37,0.20,-0.48),(1.51,-0.14,-0.19)]:
        center = offset + tilt*y + 0.055*np.sin(2.3*y)
        opening = np.maximum(np.abs(x-center) - (0.045+0.035*y), z-depth+0.08*y)
        field = -blend(-field, opening, 0.10)
    for mass in [
        ((-2.53,0.32,-0.98),(0.83,0.61,0.58),-0.3,2,0.18),
        ((-1.49,0.21,-1.08),(0.55,0.39,0.43),0.41,1,-0.21),
        (( 0.07,0.59,-0.96),(1.06,0.74,0.55),0.14,7,0.16),
        (( 1.23,0.21,-1.13),(0.53,0.39,0.41),-0.36,4,-0.27),
        (( 3.00,0.24, 0.88),(0.58,0.43,0.51),0.20,5,0.32)]:
        field = blend(field,block(p,*mass,exponent=4.3),0.055)
    return field


def field(kind, p):
    if kind == "cliff":
        return cliff(p)
    if kind == "slate":
        # Tilt each plate through the ground. The exposed tips and chipped
        # ends step back at different depths along a common bedding plane.
        layers = [((-1.15,0.16,0.11),(0.86,0.14,0.69),0.21,2,1.38),
                  ((-0.49,0.29,-0.14),(0.95,0.18,0.75),-0.14,5,1.55),
                  (( 0.23,0.37,0.17),(0.94,0.19,0.70),0.05,3,1.67),
                  (( 0.96,0.20,-0.03),(0.83,0.15,0.65),-0.22,6,1.43),
                  (( 1.48,0.095,0.13),(0.55,0.12,0.46),0.19,9,1.05),
                  (( 0.36,0.08,-0.68),(0.52,0.105,0.32),0.36,4,0.82)]
        width = 0.048
    elif kind == "boulder":
        layers = [((-0.24,0.73,0.09),(1.05,1.32,1.15),0.28,3,-0.16),
                  ((0.66,0.44,-0.09),(0.68,0.87,0.91),-0.37,6,0.33),
                  ((-0.66,0.14,-0.78),(0.57,0.38,0.43),-0.57,1,0.25)]
        width = 0.115
    elif kind == "rock":
        layers = [((-0.18,0.21,0.04),(0.79,0.51,0.70),-0.35,5,-0.30),
                  (( 0.53,0.11,-0.15),(0.40,0.34,0.45),0.18,7,0.15)]
        width = 0.061
    else:
        layers = [((-0.20,0.026,0.01),(0.16,0.095,0.13),-0.4,3,0.10),
                  (( 0.10,0.020,0.13),(0.118,0.065,0.08),0.3,4,-0.15),
                  (( 0.18,0.015,-0.16),(0.102,0.057,0.075),0.9,8,0.10),
                  ((-0.20,0.014,-0.23),(0.074,0.049,0.059),0.1,5,0.20),
                  (( 0.36,0.010,-0.01),(0.059,0.036,0.050),-0.6,7,-0.12),
                  ((-0.01,0.008,-0.11),(0.045,0.032,0.041),0.5,2,0.10),
                  ((-0.38,0.010,0.17),(0.054,0.041,0.066),0.2,1,0.18)]
        width = 0.009
    exponent = 2.5 if kind == "pebbles" else 5.3 if kind == "slate" else 4.4
    f = block(p,*layers[0],exponent=exponent)
    for layer in layers[1:]:
        f = blend(f,block(p,*layer,exponent=exponent),width)
    return f


# Grid density controls the published silhouette. Coordinates below are only
# the sampling domain. Final dimensions follow each catalogue footprint.
MODELS = {
    "rock": ((1.18,1.02,1.01),0.115,(1.88,0.73,1.61)),
    "boulder": ((1.62,2.46,1.49),0.14,(2.78,2.09,2.50)),
    "pebbles": ((0.54,0.23,0.45),0.028,(0.87,0.13,0.57)),
    "slate": ((2.6,1.35,1.5),0.088,(3.92,0.86,1.87)),
    "cliff": ((4.90,4.70,2.24),0.19,(7.97,3.94,2.96)),
}


def extract(kind, domain, step, dimensions):
    """Extract, simplify and fit one watertight stone asset."""
    burial = min(0.06,dimensions[1]*0.09)
    axes = [np.arange(lo,hi+step,step) for lo,hi in
            [(-domain[0],domain[0]),(-burial-2.37*step,domain[1]),(-domain[2],domain[2])]]
    p = np.meshgrid(*axes,indexing="ij",sparse=True)
    sdf = np.maximum(field(kind,p),-p[1]-burial)
    inside = sdf < 0
    assert not any(np.take(inside,k,axis=i).any() for i in range(3) for k in (0,-1)), kind
    vertices,faces = triangulate(sdf,axes)
    targets = {"rock":360,"boulder":650,"pebbles":560,"slate":520,"cliff":1670}
    vertices,faces = simplify(vertices,faces,targets[kind])
    # Fit horizontally around the existing pivot. The underside sits just
    # below grade so there is no coplanar patch against the road or terrain.
    lo,hi = vertices.min(0),vertices.max(0)
    scale = (np.array(dimensions)+[0,burial,0])/(hi-lo)
    fitted = (vertices-lo)*scale-[dimensions[0]/2,burial,dimensions[2]/2]
    # Consistent paired edges include the buried base and all crown joins.
    edges = np.concatenate([faces[:,[0,1]],faces[:,[1,2]],faces[:,[2,0]]])
    _,n = np.unique(np.sort(edges,axis=1),axis=0,return_counts=True)
    if not np.all(n==2):
        raise ValueError(f"{kind} has {sum(n!=2)} non-manifold edges")
    if len(np.unique(edges,axis=0)) != len(edges):
        raise ValueError(f"{kind} has inconsistent winding")
    triangles = fitted[faces]
    face_normals = np.cross(triangles[:,1]-triangles[:,0],triangles[:,2]-triangles[:,0])
    normals = np.zeros_like(vertices)
    for corner in faces.T:
        np.add.at(normals,corner,face_normals)
    normals /= np.maximum(np.linalg.norm(normals,axis=1,keepdims=True),1e-12)
    shadow = np.zeros(len(vertices))
    total = np.zeros(len(vertices))
    for i in range(24):
        y = (i+0.5)/24
        radial = np.sqrt(1-y*y)
        ray = np.array([radial*np.cos(i*2.39996),y,radial*np.sin(i*2.39996)])
        weight = np.maximum(normals@ray,0)
        blocked = np.zeros(len(vertices),dtype=bool)
        for distance in (0.075,0.17,0.33,0.58):
            sample = vertices + ray*dimensions[1]*distance/scale
            blocked |= field(kind,sample.T)<-0.018*dimensions[1]
        shadow += weight*blocked
        total += weight
    finish = np.column_stack((normals[:,1],shadow/np.maximum(total,0.01)))
    return fitted,faces[:,::-1],finish  # Godot front faces are clockwise.


def main():
    text = ['[gd_resource type="Resource" format=3]', '', '[resource]']
    for kind,(domain,step,dimensions) in MODELS.items():
        vertices,faces,finish = extract(kind,domain,step,dimensions)
        points = ', '.join(f'{v:.6f}' for v in vertices.flat)
        indices = ', '.join(str(v) for v in faces.flat)
        tones = ', '.join(f'{v:.4f}' for v in finish.flat)
        text.append(f'metadata/{kind} = [PackedVector3Array({points}), PackedInt32Array({indices}), PackedVector2Array({tones})]')
        budgets = {"rock":64,"boulder":94,"pebbles":140,"slate":106,"cliff":164}
        low,low_faces = simplify(vertices.copy(),faces[:,::-1].copy(),budgets[kind])
        low = (low-low.min(0))/np.ptp(low,axis=0)-0.5
        points = ', '.join(f'{v:.6f}' for v in low.flat)
        indices = ', '.join(str(v) for v in low_faces[:,::-1].flat)
        text.append(f'metadata/{kind}_overview = [PackedVector3Array({points}), PackedInt32Array({indices})]')
        print(f'{kind}: {len(vertices)} vertices, {len(faces)} triangles')
    DEST.parent.mkdir(parents=True,exist_ok=True)
    DEST.write_bytes(('\n'.join(text)+'\n').encode())


if __name__ == "__main__":
    main()
