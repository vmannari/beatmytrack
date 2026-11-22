"""Generate the symmetric edge-collapse recipe for the stock Super Rally.

Generate the input arrays with bake_challenger_hellcat.gd --reduction-inputs=<file>.
Pass that file and the destination recipe path as the two script arguments.
Each collapse reuses an existing vertex. Panel boundaries, hard normals and
protected fitting surfaces constrain which edges may collapse.
"""
from collections import defaultdict
import hashlib
import json
from pathlib import Path
import sys

import numpy as np


INTERIOR_TARGETS = {
    "body_paint": 10700,
    "hood_paint": 2340,
    "body_dark": 2800,
    "body_red": 584,
    "body_accent": 450,
}


# A second pass along nearly straight open edges reduces tessellation at panel joins.
BOUNDARY_TARGETS = {
    "body_paint": 7950,
    "body_dark": 2268,
    "body_red": 420,
    "body_accent": 380,
    "body_lens_red": 390,
    "body_amber": 164,
}


FINISH_TARGETS = {"body_paint": 6930, "hood_paint": 1750, "body_dark": 1550,
                  "body_red": 365, "body_lens_red": 300, "body_accent": 310}


def boundary_collapse_size(start, end, positions, neighbors, boundary, tolerance):
    shared = len(neighbors[start] & neighbors[end])
    outline = boundary.get(start)
    if not outline:
        return 2 if shared == 2 else 0
    if len(outline) != 2 or end not in outline or shared != 1:
        return 0
    other = next(i for i in outline if i != end)
    chord = positions[other] - positions[end]
    span = chord @ chord
    if span < 1e-15:
        return 0
    offset = positions[start] - positions[end]
    t = offset @ chord / span
    # A boundary contraction may remove only one triangle. The vertex must
    # lie between its two boundary neighbors and close to their chord.
    return int(0 < t < 1 and np.linalg.norm(offset - t * chord) <= tolerance)


def reduce_panel(row, target, role, previous=None, finish=False):
    points = np.asarray(row["points"])
    normals = np.asarray(row["normals"])
    faces = np.asarray(row["indices"]).reshape(-1, 3)
    positions, position_ids = np.unique(points.round(6), axis=0, return_inverse=True)
    position_ids = position_ids.reshape(-1)
    vertices_at = defaultdict(list)
    for vertex, position in enumerate(position_ids):
        vertices_at[position].append(vertex)

    by_position = {tuple(p): i for i, p in enumerate(positions)}
    reflected = [by_position.get((-x, y, z), -1) for x, y, z in positions]
    protected = set()
    if role == "body_paint":
        x, y, z = positions.T
        preserve = z > 2.05
        if previous is None:
            preserve |= (abs(x) > 0.70) & (y > 0.77) & (z < -0.75)
        if finish:
            preserve |= (abs(x) > 0.65) & (y > 0.55) & (z < -0.60)
            # Lock the door's rolled shoulder between its front and rear shut lines.
            preserve |= (abs(x) > 0.80) & (y > 0.84) & (y < 0.98) & (z > -0.74) & (z < 0.68)
        protected.update(np.flatnonzero(preserve))

    mapping = np.arange(len(points))
    if previous is not None:
        for source, destination in previous.items():
            mapping[int(source)] = destination
        faces = mapping[faces]
        a, b, c = position_ids[faces].T
        faces = faces[(a != b) & (b != c) & (c != a)]
    initial_count = len(faces)
    span_limit, plane_limit, chord_limit = 0.17, 0.0065, 0.00065
    face_limit, alignment_limit = 0.97, 0.993
    if finish and role == "body_paint":
        span_limit, plane_limit, chord_limit = 0.22, 0.013, 0.0016
        alignment_limit = 0.978
    elif finish:
        span_limit, plane_limit, chord_limit = 0.24, 0.016, 0.002
        face_limit, alignment_limit = 0.94, 0.970
    while len(faces) > target:
        geometry = position_ids[faces]
        triangles = positions[geometry]
        cross = np.cross(triangles[:, 1] - triangles[:, 0], triangles[:, 2] - triangles[:, 0])
        areas = np.linalg.norm(cross, axis=1)
        face_normals = cross / np.maximum(areas[:, None], 1e-15)
        endpoints = geometry[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
        edges, counts = np.unique(np.sort(endpoints, axis=1), axis=0, return_counts=True)
        boundary = defaultdict(set)
        if previous is None:
            locked = set(np.unique(edges[counts != 2]))
        else:
            locked = set(np.unique(edges[counts > 2]))
            for a, b in edges[counts == 1]:
                boundary[a].add(b)
                boundary[b].add(a)
        neighbors = defaultdict(set)
        incident = defaultdict(list)
        for a, b in edges:
            neighbors[a].add(b)
            neighbors[b].add(a)
        for face_index, face in enumerate(geometry):
            for position in face:
                incident[position].append(face_index)

        # Rank both collapse directions on the right side by point-to-plane error.
        quadrics = np.zeros((len(positions), 3, 3))
        planes = face_normals[:, :, None] * face_normals[:, None, :]
        for corner in range(3):
            np.add.at(quadrics, geometry[:, corner], planes)
        right_edges = edges[(positions[edges[:, 0], 0] > 0.0001) & (positions[edges[:, 1], 0] > 0.0001)]
        starts, ends = np.concatenate((right_edges, right_edges[:, ::-1])).T
        delta = positions[starts] - positions[ends]
        distances = np.linalg.norm(delta, axis=1)
        errors = np.sqrt(np.maximum(0, np.einsum("ij,ijk,ik->i", delta, quadrics[starts], delta)))
        step = np.arange(len(points))
        blocked = set()
        removed = 0
        for edge in np.argsort(errors + distances * 0.02, kind="stable"):
            a, b = starts[edge], ends[edge]
            left_a, left_b = reflected[a], reflected[b]
            if a in protected or b in protected or a in blocked or b in blocked:
                continue
            if a in locked or left_a < 0 or left_b < 0 or left_a in locked:
                continue
            edge_removed = 4
            if previous is None:
                if len(neighbors[a] & neighbors[b]) != 2 or len(neighbors[left_a] & neighbors[left_b]) != 2:
                    continue
                if distances[edge] > 0.12 or errors[edge] > 0.012:
                    continue
            else:
                if distances[edge] > span_limit or errors[edge] > plane_limit:
                    continue
                right = boundary_collapse_size(a, b, positions, neighbors, boundary, chord_limit)
                left = boundary_collapse_size(left_a, left_b, positions, neighbors, boundary, chord_limit)
                if not right or not left:
                    continue
                edge_removed = right + left

            moves = []
            for start, end in ((a, b), (left_a, left_b)):
                survivors = [f for f in incident[start] if end not in geometry[f]]
                if not survivors:
                    break
                triangles_after = positions[np.where(geometry[survivors] == start, end, geometry[survivors])]
                normal_after = np.cross(triangles_after[:, 1] - triangles_after[:, 0],
                                        triangles_after[:, 2] - triangles_after[:, 0])
                area_after = np.linalg.norm(normal_after, axis=1)
                if np.any(area_after < 1e-10) or np.any(np.sum(normal_after * face_normals[survivors], axis=1) < area_after * face_limit):
                    break
                source = np.array(vertices_at[start])
                destination = np.array(vertices_at[end])
                alignment = normals[source] @ normals[destination].T
                if np.min(alignment.max(axis=1)) < alignment_limit:
                    break
                moves.append((source, destination[alignment.argmax(axis=1)]))
            if len(moves) != 2:
                continue
            for source, destination in moves:
                step[source] = destination
            blocked.update(neighbors[a] | neighbors[b] | {a, b})
            removed += edge_removed
            if len(faces) - removed <= target:
                break
        if not removed:
            break
        mapping = step[mapping]
        faces = step[faces]
        a, b, c = position_ids[faces].T
        faces = faces[(a != b) & (b != c) & (c != a)]
    print(f"{role}: {initial_count} -> {len(faces)} triangles", flush=True)
    return {str(i): int(j) for i, j in enumerate(mapping) if i != j}


def reduce_contour(row):
    """Thin both edges of each painted seam together, retaining its physical width."""
    points = np.asarray(row["points"])
    faces = np.asarray(row["indices"]).reshape(-1, 3)
    endpoints = faces[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
    edges, counts = np.unique(np.sort(endpoints, axis=1), axis=0, return_counts=True)
    assert np.all((counts == 1) | (counts == 2)), "Expected manifold contour ribbons"
    inside = defaultdict(list)
    along = defaultdict(list)
    for (a, b), count in zip(edges, counts):
        neighbors = along if count == 1 else inside
        neighbors[a].append(b)
        neighbors[b].append(a)
    # The shorter interior edge spans the seam. The longer one is its quad diagonal.
    assert all(len(inside[a]) == 2 for a in range(len(points)))
    opposite = {
        a: min(inside[a], key=lambda b: np.linalg.norm(points[b] - points[a]))
        for a in range(len(points))
    }
    for a, b in opposite.items():
        assert opposite[b] == a and len(along[a]) == 2
        assert set(along[b]) == {opposite[i] for i in along[a]}
        assert 0.0001 < np.linalg.norm(points[a] - points[b]) < 0.006
    visited = set()
    remap = {}
    for start in range(len(points)):
        if start in visited:
            continue
        path = [start, along[start][0]]
        while True:
            following = next(i for i in along[path[-1]] if i != path[-2])
            if following == start:
                break
            assert following not in visited and following not in path
            path.append(following)
        pairs = np.asarray([(i, opposite[i]) for i in path])
        visited.update(pairs.ravel())
        rails = points[pairs]
        # Keep all original trunk shut-line stations for their fitted paint backing.
        if np.max(rails[:, :, 2]) > 1.4:
            continue
        centers = rails.mean(axis=1)
        # Anchor on a geometric extremum and its most distant station.
        anchor = np.lexsort((abs(centers[:, 0]), centers[:, 1], centers[:, 2]))[0]
        rails = np.roll(rails, -anchor, axis=0)
        pairs = np.roll(pairs, -anchor, axis=0)
        far = int(np.argmax(np.linalg.norm(rails.mean(axis=1) - rails[0].mean(axis=0), axis=1)))
        rails = np.concatenate([rails, rails[:1]])
        pairs = np.concatenate([pairs, pairs[:1]])
        center = rails.mean(axis=1)
        across = rails[:, 1] - rails[:, 0]
        axis = across / np.linalg.norm(across, axis=1)[:, None]
        spans = [(0, far), (far, len(path))]
        while spans:
            first, last = spans.pop()
            if last <= first + 1:
                continue
            chord = center[last] - center[first]
            span_length = np.linalg.norm(chord)
            interior = slice(first + 1,last)
            t = np.clip((center[interior] - center[first]) @ chord / max(span_length**2, 1e-16), 0, 1)
            interpolated = rails[first] + t[:, None, None] * (rails[last] - rails[first])
            distance = np.max(np.linalg.norm(rails[interior] - interpolated, axis=2), axis=1)
            direction = axis[first] + t[:, None] * (axis[last] - axis[first])
            angle_error = np.linalg.norm(axis[interior] - direction, axis=1)
            error = np.maximum(distance / 0.00030, angle_error / 0.055)
            if np.max(error) > 1 or span_length > 0.105:
                offset = np.argmax(error) if np.max(error) > 1 else np.argmin(abs(t - 0.5))
                split = first + 1 + int(offset)
                spans.extend([(first, split), (split, last)])
            else:
                for removed in range(first + 1, last):
                    for side in range(2):
                        remap[str(pairs[removed, side])] = int(pairs[first, side])
    return remap


def smooth_chart_seams(row, remap, role):
    """Share shading at split vertices only across shallow, manifold panel joins."""
    points = np.asarray(row["points"])
    normals = np.asarray(row["normals"])
    normals /= np.linalg.norm(normals, axis=1)[:, None]
    mapping = np.arange(len(points))
    for source, target in remap.items():
        mapping[int(source)] = target
    faces = mapping[np.asarray(row["indices"]).reshape(-1, 3)]
    _, position_ids = np.unique(points.round(6), axis=0, return_inverse=True)
    geometry = position_ids.reshape(-1)[faces]
    keep = np.all(geometry != np.roll(geometry, 1, axis=1), axis=1)
    faces, geometry = faces[keep], geometry[keep]
    a, b, c = points[faces].transpose(1, 0, 2)
    cross = np.cross(b - a, c - a)
    directions = cross / np.maximum(np.linalg.norm(cross, axis=1)[:, None], 1e-20)
    edges = defaultdict(list)
    for index, triangle in enumerate(geometry):
        for i, j in ((0, 1), (1, 2), (2, 0)):
            if triangle[i] > triangle[j]:
                i, j = j, i
            edges[triangle[i], triangle[j]].append((index, faces[index, i], faces[index, j]))

    adjacency = defaultdict(set)
    pinned = set()
    face_limit = np.cos(np.deg2rad(12))
    normal_limit = np.cos(np.deg2rad(20))
    for sides in edges.values():
        if len(sides) != 2:
            if len(sides) > 2:
                for _, i, j in sides:
                    pinned.update((i, j))
            continue
        (f, a, b), (g, c, d) = sides
        if directions[f] @ directions[g] < face_limit or min(normals[a] @ normals[c], normals[b] @ normals[d]) < normal_limit:
            pinned.update((a, b, c, d))
            continue
        for i, j in ((a, c), (b, d)):
            if i != j:
                adjacency[i].add(j)
                adjacency[j].add(i)

    result = {}
    pending = set(adjacency)
    while pending:
        group = {pending.pop()}
        todo = list(group)
        while todo:
            other = adjacency[todo.pop()] & pending
            pending.difference_update(other)
            group.update(other)
            todo.extend(other)
        if group & pinned:
            continue
        ids = sorted(group)
        if role == "body_paint" and points[ids[0], 2] > 2.05:
            continue
        shared = normals[ids].mean(axis=0)
        shared /= np.linalg.norm(shared)
        agreement = normals[ids] @ shared
        if agreement.min() < np.cos(np.deg2rad(10)) or agreement.min() > np.cos(np.deg2rad(0.01)):
            continue
        for index in ids:
            result[str(index)] = shared.round(8).tolist()
    return result


def fair_bonnet_normals(row, remap, overrides):
    """Fit a smooth, local tangent field to the dense outer bonnet."""
    points = np.asarray(row["points"])
    authored = np.asarray(row["normals"])
    x, y, z = points.T
    top = (authored[:, 1] > .24) & (y > .82)
    # The scoop mouth and extractor returns are separate hard surfaces. Keep
    # their height discontinuities out of the fit across the top skin.
    extractors = (abs(abs(x) - .525) < .095) & (abs(z + 1.49) < .145)
    fit = top & ~extractors & (z > -1.924)
    samples = np.unique(points[fit].round(6), axis=0)
    # Give each geometric station the same weight across crease and UV splits.
    positive = samples[samples[:, 0] >= 0]
    mapped = np.asarray([remap.get(str(i), i) for i in range(len(points))])
    faces = mapped[np.asarray(row["indices"]).reshape(-1, 3)]
    active = np.zeros(len(points), dtype=bool)
    active[faces.ravel()] = True
    for i in np.flatnonzero(active & fit & (abs(x) < .72)):
        p = points[i].copy()
        side = -1.0 if p[0] < 0 else 1.0
        p[0] = abs(p[0])
        coordinates = samples if p[0] < .18 else positive
        delta = coordinates - p
        radius = (delta[:, 0] / .061) ** 2 + (delta[:, 2] / .090) ** 2
        near = radius < 5.0
        if np.count_nonzero(near) < 8:
            continue
        dx, dy, dz = delta[near].T
        u, v = dx / .061, dz / .090
        basis = np.column_stack([np.ones(len(u)), u, v, u*u, u*v, v*v])
        scale = np.exp(-.5 * radius[near])
        coeff, _, rank, _ = np.linalg.lstsq(basis * scale[:, None], dy * scale, rcond=None)
        if rank != 6:
            continue
        target = np.array([-side * coeff[1] / .061, 1.0, -coeff[2] / .090])
        target /= np.linalg.norm(target)
        prior = np.asarray(overrides.get(str(i), authored[i]))
        # Blend into the preserved return at the mouth and into the fender
        # roll at the bonnet's outer edge.
        strength = min(1.0, (z[i]+1.924)/.10, (.72-abs(x[i]))/.12)
        strength = strength**2 * (3 - 2*strength)
        if np.dot(prior, target) < .87:
            continue
        result = prior * (1-strength) + target * strength
        overrides[str(i)] = (result / np.linalg.norm(result)).round(8).tolist()


def extend_opening_edges(row, remap, role):
    """Overlap the existing lamp pockets and panes with their adjacent returns."""
    points = np.asarray(row["points"])
    mapped = np.asarray([remap.get(str(i), i) for i in range(len(points))])
    faces = mapped[np.asarray(row["indices"]).reshape(-1, 3)]
    positions, ids = np.unique(points.round(5), axis=0, return_inverse=True)
    ids = ids.reshape(-1)
    neighbors = defaultdict(set)
    for a, b, c in ids[faces]:
        neighbors[a].update((b, c))
        neighbors[b].update((a, c))
        neighbors[c].update((a, b))
    members = defaultdict(list)
    for i in np.unique(faces):
        members[ids[i]].append(i)
    pending = set(neighbors)
    result = {}
    while pending:
        component = [pending.pop()]
        for point in component:
            linked = neighbors[point] & pending
            pending.difference_update(linked)
            component.extend(linked)
        lo = positions[component].min(axis=0)
        hi = positions[component].max(axis=0)
        vertices = [i for point in component for i in members[point]]
        moved = points[vertices].copy()
        x, y, z = moved.T
        if role == "body_glass" and lo[0] < -.7 and hi[0] > .7 and hi[2] < 0:
            # The outer frit continues a few millimetres under the cowl and A pillars.
            x *= 1.025
            y[:] = 1.13 + 1.027 * (y - 1.13)
            z[:] = -.55 + 1.039 * (z + .55)
        elif role == "body_glass" and lo[0] * hi[0] > 0 and hi[2] > 0 and hi[2] < 1:
            y[:] = 1.125 + 1.032 * (y - 1.125)
            z[:] = (lo[2]+hi[2])/2 + 1.03 * (z - (lo[2]+hi[2])/2)
        elif role == "body_dark" and lo[0] < -.75 and hi[0] > .75 and hi[2] < -2.05:
            # Turn the outer carrier edge inward behind the painted nose.
            t = np.clip((abs(x) - .60) / .165, 0, 1)
            x += np.sign(x) * .049 * t**2
            z += .018 * t**2
            # Slight overlap at the top edge seats under the bonnet lip.
            y += np.clip((y - .72) / .07, 0, 1) * (.009 - .006*t)
            y -= np.maximum(.65 - y, 0) * .25 * t
        elif role == "body_dark" and lo[0] < -.78 and hi[0] > .78 and .32 < lo[1] < .34 and hi[2] < -1.99:
            # The lower intake bed reaches down behind the beam and corner ducts.
            y[:] = .50 + 1.40 * (y - .50)
            z += .014
            x *= 1.025
        elif role == "body_dark" and lo[0] < -.78 and hi[0] > .78 and lo[2] > 2:
            x *= 1.027
            y[:] = .850 + 1.15 * (y - .850)
            y += np.clip((y - .915) / .03, 0, 1) * .012 * (abs(x)/.83)**2
            z -= .006 * (abs(x)/.83)**3
        else:
            continue
        for i, point in zip(vertices, moved):
            result[str(i)] = point.round(8).tolist()
    return result


if __name__ == "__main__":
    panels = json.loads(Path(sys.argv[1]).read_text())["simple"]
    recipe = {}
    for role in dict.fromkeys([*INTERIOR_TARGETS, *BOUNDARY_TARGETS, "body_contour", "body_glass"]):
        panel = panels[role]
        indices = np.asarray(panel["indices"], dtype="<i4")
        remap = {}
        if role in INTERIOR_TARGETS:
            remap = reduce_panel(panel, INTERIOR_TARGETS[role], role)
        if role in BOUNDARY_TARGETS:
            remap = reduce_panel(panel, BOUNDARY_TARGETS[role], role, remap)
        if role in FINISH_TARGETS:
            remap = reduce_panel(panel, FINISH_TARGETS[role], role, remap, finish=True)
        if role == "body_contour":
            remap = reduce_contour(panel)
        recipe[role] = {
            "source_triangles": len(indices) // 3,
            "vertex_count": len(panel["points"]),
            "index_sha256": hashlib.sha256(indices.tobytes()).hexdigest(),
            "remap": remap,
        }
        if role in {"body_paint", "hood_paint", "body_dark"}:
            recipe[role]["normals"] = smooth_chart_seams(panel, remap, role)
        if role == "hood_paint":
            fair_bonnet_normals(panel, remap, recipe[role]["normals"])
        if role in {"body_glass", "body_dark"}:
            recipe[role]["positions"] = extend_opening_edges(panel, remap, role)
    Path(sys.argv[2]).write_text(json.dumps(recipe, separators=(",", ":")))
