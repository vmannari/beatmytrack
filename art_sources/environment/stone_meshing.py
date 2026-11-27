"""Offline isosurface extraction and topology-preserving quadric reduction."""
from itertools import permutations
import numpy as np


def triangulate(sdf, axes):
    """Cut six consistently oriented tetrahedra per grid cell.

    The undirected pair of lattice indices identifies a cut vertex even on
    a cell diagonal. Adjacent cells therefore share the very same edge.
    """
    grid = np.arange(sdf.size).reshape(sdf.shape)
    positions = np.stack(np.meshgrid(*axes,indexing="ij"),axis=-1).reshape(-1,3)
    values = sdf.ravel()
    dims = np.array(sdf.shape)-1
    triangles = []
    for order in permutations(range(3)):
        corners = np.vstack((np.zeros(3,int),np.eye(3,dtype=int)[list(order)])).cumsum(axis=0)
        groups = np.stack([grid[tuple(slice(d,d+n) for d,n in zip(c,dims))].ravel() for c in corners],axis=1)
        masks = ((values[groups]<0) * [1,2,4,8]).sum(axis=1)
        for mask in range(1,15):
            tet = groups[masks==mask]
            if not len(tet):
                continue
            inside = [i for i in range(4) if mask & (1<<i)]
            outside = [i for i in range(4) if i not in inside]
            if len(inside) == 2:
                a,b = inside
                c,d = outside
                cut = [(a,c),(a,d),(b,d),(b,c)]
                indices = [(0,1,2),(0,2,3)]
            else:
                tip,others = (inside[0],outside) if len(inside)==1 else (outside[0],inside)
                cut = [(tip,i) for i in others]
                indices = [(0,1,2)]
            outward = corners[outside].mean(0)-corners[inside].mean(0)
            mids = np.array([(corners[a]+corners[b])*0.5 for a,b in cut])
            reverse = np.dot(np.cross(mids[1]-mids[0],mids[2]-mids[0]),outward)<0
            keys = np.stack([np.sort(tet[:,[a,b]],axis=1) for a,b in cut],axis=1)
            for tri in indices:
                triangles.append(keys[:,list(reversed(tri)) if reverse else list(tri)])
    edges, indices = np.unique(np.concatenate(triangles).reshape(-1,2),axis=0,return_inverse=True)
    a,b = edges.T
    t = values[a]/(values[a]-values[b])
    return positions[a]+(positions[b]-positions[a])*t[:,None], indices.reshape(-1,3)


def simplify(vertices, faces, target):
    """Contract disjoint one-ring neighbourhoods with a local foldover check."""
    vertices = vertices.copy()
    p = vertices[faces]
    normals = np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0])
    area = np.linalg.norm(normals,axis=1)
    normals /= np.maximum(area[:,None],1e-20)
    planes = np.column_stack((normals,-np.sum(normals*p[:,0],axis=1)))
    quadrics = np.zeros((len(vertices),4,4))
    # A small point penalty maintains reasonably spaced samples on low
    # curvature surfaces, where many plane-only errors otherwise tie at zero.
    regularizer = 0.0007
    for corner in faces.T:
        np.add.at(quadrics,corner,planes[:,:,None]*planes[:,None,:]*area[:,None,None])
        for axis in range(3):
            np.add.at(quadrics[:,axis,axis],corner,area*regularizer)
            np.add.at(quadrics[:,axis,3],corner,-area*regularizer*vertices[corner,axis])
            np.add.at(quadrics[:,3,axis],corner,-area*regularizer*vertices[corner,axis])
        np.add.at(quadrics[:,3,3],corner,area*regularizer*np.sum(vertices[corner]**2,axis=1))
    while len(faces)>target:
        edges = np.unique(np.sort(np.concatenate([faces[:,[0,1]],faces[:,[1,2]],faces[:,[2,0]]]),axis=1),axis=0)
        a,b = edges.T
        q = quadrics[a]+quadrics[b]
        point = np.linalg.solve(q[:,:3,:3],-q[:,:3,3,None])[:,:,0]
        midpoint = (vertices[a]+vertices[b])*0.5
        far = np.linalg.norm(point-midpoint,axis=1)>0.68*np.linalg.norm(vertices[a]-vertices[b],axis=1)
        point[far] = midpoint[far]
        h = np.column_stack((point,np.ones(len(point))))
        costs = np.einsum('ij,ijk,ik->i',h,q,h)
        adjacent = [set() for _ in vertices]
        incident = [[] for _ in vertices]
        for i,j in edges:
            adjacent[i].add(j)
            adjacent[j].add(i)
        for i,tri in enumerate(faces):
            for v in tri:
                incident[v].append(i)
        blocked = np.zeros(len(vertices),dtype=bool)
        remap = np.arange(len(vertices))
        count = 0
        for k in np.argsort(costs,kind="stable"):
            i,j = edges[k]
            if blocked[i] or blocked[j] or len(adjacent[i]&adjacent[j])!=2:
                continue
            if len(adjacent[i]|adjacent[j])<=4:
                continue
            # Common faces disappear; every surviving face must keep its
            # orientation and a non-zero area after moving the two corners.
            keep = list(set(incident[i]) ^ set(incident[j]))
            tris = faces[keep]
            old = vertices[tris]
            new = old.copy()
            new[(tris==i)|(tris==j)] = point[k]
            old_n = np.cross(old[:,1]-old[:,0],old[:,2]-old[:,0])
            new_n = np.cross(new[:,1]-new[:,0],new[:,2]-new[:,0])
            if np.any(np.sum(old_n*new_n,axis=1)<=0.06*np.linalg.norm(old_n,axis=1)*np.linalg.norm(new_n,axis=1)):
                continue
            remap[j] = i
            vertices[i] = point[k]
            quadrics[i] = q[k]
            blocked[list(adjacent[i]|adjacent[j])] = True
            count += 1
            if len(faces)-count*2<=target:
                break
        if not count:
            break
        faces = remap[faces]
        faces = faces[(faces[:,0]!=faces[:,1])&(faces[:,1]!=faces[:,2])&(faces[:,2]!=faces[:,0])]
    used, indices = np.unique(faces,return_inverse=True)
    return vertices[used],indices.reshape(-1,3)
