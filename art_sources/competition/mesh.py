"""Offline indexed surfaces in unscaled Godot metres. +Y up, -Z forward."""
from collections import defaultdict
from math import cos, sin, pi
from pathlib import Path
import struct

import numpy as np


def mix(a, b, t):
    return a + (b - a) * t


def clamp(x, lo=0., hi=1.):
    return min(hi, max(lo, x))


def smooth(x):
    t = clamp(x)
    return t*t*(3-2*t)


def samples(count, a=0., b=1.):
    return np.linspace(a, b, count+1)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-15)


def signed_pow(x, e):
    return np.copysign(abs(x)**e, x)


class Bank:
    def __init__(self, full):
        self.full = full
        self.parts = defaultdict(lambda: defaultdict(list))
        self.group = "Chassis"

    def resolution(self, race, full):
        return full if self.full else race

    def grid(self, material, points, hint, wrap_u=False, wrap_v=False, uv=None, normals=None):
        p = np.asarray(points, dtype=float)
        dv, du = np.gradient(p, axis=(0, 1))
        if wrap_u:
            du[:, 0] = du[:, -1] = (p[:, 1]-p[:, -2])*.5
        if wrap_v:
            dv[0] = dv[-1] = (p[1]-p[-2])*.5
        normal = np.cross(du, dv)
        hint = np.broadcast_to(hint, p.shape)
        flip = (normal*hint).sum() < 0
        if flip:
            normal *= -1
        normal = unit(np.where(np.linalg.norm(normal, axis=-1, keepdims=True) > 1e-12, normal, hint))
        if normals is not None:
            normal=normals
        h, w = p.shape[:2]
        if uv is None:
            uv = np.stack(np.meshgrid(samples(w-1),samples(h-1)), axis=-1)
        if not self.full:
            # Cull redundant rings of a pressing, only when an interpolated row
            # agrees across the whole panel. Retain hard edges and glazed/atlas UVs.
            for axis in [0,1]:
                positions=np.swapaxes(p,0,axis)
                directions=np.swapaxes(normal,0,axis)
                mapping=np.swapaxes(uv,0,axis)
                count=len(positions)
                if count<3: continue
                retained=[0]
                for end in range(2,count):
                    start=retained[-1]
                    delta=positions[end]-positions[start]
                    lengths=np.sum(delta*delta,axis=-1)
                    for row in range(start+1,end):
                        t=np.clip(np.sum((positions[row]-positions[start])*delta,axis=-1)/np.maximum(lengths,1e-20),0,1)[:,None]
                        t=np.where(lengths[:,None]>1e-14,t,(row-start)/(end-start))
                        err=np.linalg.norm(positions[row]-mix(positions[start],positions[end],t),axis=-1)
                        angle=np.sum(directions[row]*unit(mix(directions[start],directions[end],t)),axis=-1)
                        tex=np.max(abs(mapping[row]-mix(mapping[start],mapping[end],t)))
                        if max(err)>.00042 or min(angle)<.9994 or (material in ["glass","marking","tyre","slick"] and tex>.001):
                            retained.append(end-1)
                            break
                retained.append(count-1)
                p=np.take(p,retained,axis=axis)
                normal=np.take(normal,retained,axis=axis)
                uv=np.take(uv,retained,axis=axis)
            h,w=p.shape[:2]
        a = (np.arange(h-1)[:, None]*w+np.arange(w-1)).ravel()
        indices = np.stack((a, a+w, a+1, a+1, a+w, a+w+1), axis=1).reshape(-1, 3)
        if flip:
            indices = indices[:, ::-1]
        verts = p.reshape(-1, 3)
        corners = verts[indices]
        keep = np.linalg.norm(np.cross(corners[:,1]-corners[:,0], corners[:,2]-corners[:,0]), axis=1)>1e-12
        self.parts[self.group][material].append((verts, normal.reshape(-1,3), np.asarray(uv).reshape(-1,2), indices[keep].ravel()))

    def patch(self, mat, fn, us, vs, hint):
        self.grid(mat, [[fn(u,v) for u in us] for v in vs], hint)

    def marking(self, cell, fn, hint):
        col,row=cell%2,cell//2
        us,vs=samples(6),samples(3)
        u,v=np.meshgrid(us,vs)
        uv=np.stack(((col+(8+u*496)/512)/2,(row+(5+v*118)/128)/8),axis=-1)
        self.grid("marking",[[fn(x,y) for x in us] for y in vs],hint,uv=uv)

    def box(self, mat, center, size, bevel=.012, basis=None):
        # Six rounded patches meet on identical points; flat panel centres stay flat.
        half = np.array(size)*.5
        core = half - min(bevel, min(half)*.82)
        radius = half[0]-core[0]
        basis = np.eye(3) if basis is None else np.asarray(basis)
        for axis in range(3):
            i, j = (axis+1)%3, (axis+2)%3
            for side in [-1,1]:
                face = np.eye(3)[axis]*side
                def axis_rows(k):
                    return np.unique(np.r_[-half[k], -core[k], core[k], half[k]])
                u,v = np.meshgrid(axis_rows(i),axis_rows(j))
                p = np.zeros((*u.shape,3))
                p[:,:,axis],p[:,:,i],p[:,:,j] = half[axis]*side,u,v
                c = np.clip(p,-core,core)
                n = unit(p-c)
                self.grid(mat,(c+n*radius)@basis.T+center,face@basis.T,normals=n@basis.T)

    def beam(self, mat, start, end, width, depth, bevel=.006):
        start, end = np.array(start), np.array(end)
        axis = unit(end-start)
        ref = [1,0,0] if abs(axis[0])<.92 else [0,0,1]
        z = unit(np.cross(ref,axis))
        x = np.cross(axis,z)
        self.box(mat,(start+end)*.5,(width,np.linalg.norm(end-start),depth),bevel,np.array([x,axis,z]).T)

    def tube(self, mat, path, radius, segments=8, bend=0., caps=True):
        path = np.asarray(path,dtype=float)
        if bend and len(path)>2:
            for _ in range(self.resolution(1,2)):
                path=np.vstack([path[0], np.stack((mix(path[:-1],path[1:],bend),mix(path[:-1],path[1:],1-bend)),axis=1).reshape(-1,3),path[-1]])
        tangent=unit(np.gradient(path,axis=0))
        ref=np.eye(3)[np.argmin(abs(tangent[0]))]
        radial=[]
        for d in tangent:
            ref=unit(ref-d*np.dot(ref,d))
            angles=samples(segments,0,2*pi)
            radial.append(np.cos(angles)[:,None]*ref+np.sin(angles)[:,None]*np.cross(d,ref))
        radial=np.asarray(radial)
        rings=path[:,None,:]+radius*radial
        self.grid(mat,rings,radial,wrap_u=True)
        if caps:
            for row,side in [(0,-1),(-1,1)]:
                self.grid(mat,[np.tile(path[row],(segments+1,1)),rings[row]],side*tangent[row],wrap_u=True)

    def lathe(self, mat, origin, axis, profile, segments):
        """Profile in axial offset/radius pairs, wound from back edge to face."""
        axis=unit(np.asarray(axis,dtype=float))
        across=unit(np.cross(axis,np.eye(3)[np.argmin(abs(axis))]))
        theta=samples(segments,0,2*pi)[:,None]
        radial=np.cos(theta)*across+np.sin(theta)*np.cross(axis,across)
        profile=np.asarray(profile)
        dp,dr=np.gradient(profile,axis=0).T
        p=origin+profile[:,0,None,None]*axis+profile[:,1,None,None]*radial
        hints=dp[:,None,None]*radial-dr[:,None,None]*axis
        self.grid(mat,p,hints,wrap_u=True)

    def loft(self, mat, stations, exponent=.7, segments=32):
        """Closed moulding through (z, x-centre, y-centre, half-width, half-height)."""
        theta=samples(segments,0,2*pi)
        a=signed_pow(np.cos(theta),exponent)
        b=signed_pow(np.sin(theta),exponent)
        p=np.array([np.stack((x+w*a,y+h*b,np.full_like(a,z)),axis=1) for z,x,y,w,h in stations])
        self.grid(mat,p,np.stack((a,b,np.zeros_like(a)),axis=1),wrap_u=True)
        for row,side in [(0,-1),(-1,1)]:
            z,x,y,_,_=stations[row]
            self.grid(mat,[np.tile((x,y,z),(segments+1,1)),p[row]],(0,0,side),wrap_u=True)

    def write(self, path):
        def string(f, value):
            raw=value.encode("ascii")
            f.write(struct.pack("<I",len(raw))+raw)
        Path(path).parent.mkdir(parents=True,exist_ok=True)
        with open(path,"wb") as f:
            f.write(b"BMC1"+struct.pack("<I",len(self.parts)))
            for name,surfaces in self.parts.items():
                string(f,name)
                f.write(struct.pack("<I",len(surfaces)))
                for mat,chunks in surfaces.items():
                    string(f,mat)
                    offsets=np.cumsum([0]+[len(c[0]) for c in chunks[:-1]])
                    indices=np.concatenate([c[3]+offset for c,offset in zip(chunks,offsets)]).astype("<i4")
                    f.write(struct.pack("<II",sum(len(c[0]) for c in chunks),len(indices)))
                    for channel in range(3):
                        f.write(np.concatenate([c[channel] for c in chunks]).astype("<f4").tobytes())
                    f.write(indices.tobytes())
