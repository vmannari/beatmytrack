#pragma once

// CPU-only grids shared by the compiler and the editor. Float fields round at
// every stored sample, as they do in Godot's PackedFloat32Array.
namespace editor_raster {
inline bool valid_grid(int64_t count, Vector2i size) {
    return size.x > 0 && size.y > 0 && int64_t(size.x) * size.y == count;
}

inline Array runs(const PackedInt32Array &cells, Vector2i size) {
    Array result;
    if (!valid_grid(cells.size(), size)) return result;
    const int32_t *values = cells.ptr();
    for (int y = 0; y < size.y; ++y) {
        const int32_t *row = values + int64_t(y) * size.x;
        int first = 0;
        for (int x = 1; x <= size.x; ++x) {
            if (x < size.x && row[x] == row[first]) continue;
            result.append(Array::make(first, y, x - first, 1, row[first]));
            first = x;
        }
    }
    return result;
}

inline Dictionary masks(const PackedInt32Array &cells, Vector2i size, const PackedInt32Array &low_channels, bool regions) {
    Dictionary result;
    if (!valid_grid(cells.size(), size) || low_channels.size() != 8) return result;
    const int32_t *values = cells.ptr(), *slots = low_channels.ptr();
    for (int i = 0; i < 8; ++i) if (slots[i] < -1 || slots[i] > 3) return result;
    PackedByteArray low, high;
    low.resize(cells.size() * 4); high.resize(cells.size() * 4);
    uint8_t *lo = low.ptrw(), *hi = high.ptrw();
    std::memset(lo, 0, low.size()); std::memset(hi, 0, high.size());
    int occupied = 0;
    for (int64_t i = 0; i < cells.size(); ++i) {
        const int kind = values[i];
        if (kind < 0 || kind > 7) return result;
        if (slots[kind] >= 0) {
            lo[i * 4 + slots[kind]] = 255;
            occupied |= 1 << slots[kind];
        }
        if (kind >= 4) {
            hi[i * 4 + kind - 4] = 255;
            occupied |= 1 << kind;
        }
    }
    int bank_channel = -1, eligible = 0;
    if (regions) {
        for (int i = 7; i >= 0; --i) {
            if (!(occupied & (1 << i))) { bank_channel = i; break; }
        }
    }
    if (bank_channel >= 0) {
        uint8_t *flags = (bank_channel < 4 ? lo : hi) + (bank_channel % 4);
        std::vector<uint8_t> horizontal(cells.size());
        for (int y = 0; y < size.y; ++y) {
            const int64_t row = int64_t(y) * size.x;
            int x = 0;
            while (x < size.x) {
                int end = x + 1;
                while (end < size.x && values[row + x] == values[row + end]) ++end;
                for (int col = x == 0 ? x : x + 2; col < (end == size.x ? end : end - 2); ++col)
                    horizontal[row + col] = 1;
                x = end;
            }
        }
        for (int x = 0; x < size.x; ++x) {
            int y = 0;
            while (y < size.y) {
                const int64_t start = int64_t(y) * size.x + x;
                if (!horizontal[start]) { ++y; continue; }
                int end = y + 1;
                while (end < size.y) {
                    const int64_t next = int64_t(end) * size.x + x;
                    if (!horizontal[next] || values[next] != values[start]) break;
                    ++end;
                }
                for (int row = y == 0 ? y : y + 2; row < (end == size.y ? end : end - 2); ++row) {
                    flags[4 * (int64_t(row) * size.x + x)] = 255;
                    ++eligible;
                }
                y = end;
            }
        }
    }
    result["low"] = low; result["high"] = high;
    result["channel"] = bank_channel < 0 ? -1 : bank_channel % 4;
    result["in_low"] = bank_channel < 4;
    result["eligible"] = eligible;
    return result;
}

inline Dictionary desert_field(const PackedInt32Array &cells, const PackedInt32Array &deck, Vector2i size,
                               double spacing, Vector2 extent, double depth) {
    Dictionary result;
    if (!valid_grid(cells.size(), size) || deck.size() != cells.size() || spacing <= 0) return result;
    PackedFloat32Array field;
    field.resize(cells.size());
    float *values = field.ptrw();
    const int32_t *ground = cells.ptr(), *decks = deck.ptr();
    for (int64_t i = 0; i < cells.size(); ++i) values[i] = (ground[i] == 0 || decks[i] >= 0) ? 0.0f : 1000.0f;
    const double diagonal = spacing * std::sqrt(2.0);
    for (int step : {1, -1}) {
        for (int row = 0; row < size.y; ++row) {
            const int y = step == 1 ? row : size.y - 1 - row;
            for (int col = 0; col < size.x; ++col) {
                const int x = step == 1 ? col : size.x - 1 - col;
                const int64_t i = int64_t(y) * size.x + x, previous = i - int64_t(step) * size.x;
                if (x-step >= 0 && x-step < size.x) values[i] = std::min(double(values[i]),values[i-step]+spacing);
                if (y-step < 0 || y-step >= size.y) continue;
                values[i] = std::min(double(values[i]),values[previous]+spacing);
                if (x > 0) values[i] = std::min(double(values[i]),values[previous-1]+diagonal);
                if (x+1 < size.x) values[i] = std::min(double(values[i]),values[previous+1]+diagonal);
            }
        }
    }
    Rect2 bounds;
    bool first = true;
    for (int y = 0; y < size.y; ++y) {
        for (int x = 0; x < size.x; ++x) {
            const int64_t i = int64_t(y) * size.x + x;
            const double t = std::clamp((values[i] - 0.75) / 1.25, 0.0, 1.0);
            values[i] = -depth * (1.0 - t * t * (3.0 - 2.0 * t));
            if (values[i] == 0) continue;
            const Vector2 point((x + 0.5) * spacing - extent.x, extent.y - (y + 0.5) * spacing);
            if (first) { bounds = Rect2(point, Vector2()); first = false; }
            else bounds.expand_to(point);
        }
    }
    result["field"] = field; result["bounds"] = first ? bounds : bounds.grow(spacing * 2.0);
    return result;
}

inline Dictionary cover_sites(const PackedInt32Array &cells, const PackedInt32Array &deck, Vector2i size,
                              Vector2 extent, double spacing, bool desert, const PackedVector2Array &objects) {
    if (!valid_grid(cells.size(),size) || deck.size()!=cells.size() || spacing<=0) return {};
    struct Site { uint32_t priority, seed; int x,y; };
    std::vector<Site> candidates;
    const int32_t *ground=cells.ptr(), *decks=deck.ptr();
    const int stride=std::max(1,int(std::ceil(3.7/spacing)));
    const int jitter=std::max(1,int(std::floor(stride*0.4)));
    for (int y=stride; y<size.y-stride; y+=stride) for (int x=stride; x<size.x-stride; x+=stride) {
        const uint32_t seed=(uint32_t(x)*73856093u ^ uint32_t(y)*19349663u) & 0x7fffffffu;
        const int value=ground[y*size.x+x];
        if ((value!=1 && value!=7) || seed%3==0) continue;
        uint32_t priority=((seed^(seed>>16))*0x45d9f3bu)&0x7fffffffu;
        priority=((priority^(priority>>16))*0x45d9f3bu)&0x7fffffffu;
        candidates.push_back({priority^(priority>>16),seed,x,y});
    }
    std::sort(candidates.begin(),candidates.end(),[](const Site &a,const Site &b) {
        return std::tie(a.priority,a.x,a.y)<std::tie(b.priority,b.x,b.y);
    });
    const double radius=desert?1.2:1.3;
    const int reach=int(std::ceil(radius/spacing));
    Array accepted;
    for (const Site &s:candidates) {
        const int x=s.x+int(s.seed%(jitter*2+1))-jitter, y=s.y+int((s.seed/11)%(jitter*2+1))-jitter;
        if (x<reach || y<reach || x+reach>=size.x || y+reach>=size.y) continue;
        const Vector2 point((x+0.5)*spacing-extent.x,extent.y-(y+0.5)*spacing);
        bool clear=true;
        for (int64_t i=0; i<objects.size() && clear; ++i) clear=point.distance_to(objects.ptr()[i])>=radius+3.0;
        for (int row=y-reach; row<=y+reach && clear; ++row) for (int col=x-reach; col<=x+reach; ++col) {
            const int64_t index=int64_t(row)*size.x+col;
            if ((ground[index]!=1 && ground[index]!=7) || decks[index]>=0) { clear=false; break; }
        }
        if (clear) accepted.append(Vector2i(s.x,s.y));
        if (accepted.size()==480) break;
    }
    Dictionary result; result["sites"]=accepted; return result;
}

// Sand bank profiles retain the float boundaries of the engine vectors. Chips
// still use the original site selection and follow their section immediately.
inline PackedVector3Array bank_profile(Object *source,Vector2 anchor,Vector2 normal) {
    if (!source || !source->is_class("Noise")) return {};
    const auto noise=[source](Vector2 p){return winter_geometry::noise(source,p);};
    constexpr double offsets[]={0.65,0.88,1.12,1.42,1.65,1.85,2.15,2.60,3.10};
    constexpr double profile[]={0.0,0.08,0.30,0.64,0.93,1.0,0.80,0.34,0.0};
    constexpr double lean[]={0.0,0.08,0.30,0.68,0.95,1.0,0.80,0.36,0.0};
    const Vector2 outward=normal.normalized();
    const double broad=noise(anchor),broken=noise(anchor*3.3f+Vector2(7,13));
    const double deposit=winter_geometry::smooth(-0.38,-0.08,noise(anchor*0.55f+Vector2(61,29)));
    const double height=std::clamp(0.30+broad*0.13+broken*0.065,0.13,0.34)*(0.10+deposit*0.90);
    const double width=1.0+noise(anchor*0.7f+Vector2(31,17))*0.45;
    const double toe=noise(anchor*1.5f+Vector2(11,37))*0.32;
    const double tilt=noise(anchor*1.25f+Vector2(19,71))*0.90;
    PackedVector3Array vertices;vertices.resize(9);
    Vector3 *p=vertices.ptrw();
    double previous=-std::numeric_limits<double>::infinity();
    for (int i=0;i<9;++i) {
        const double offset=std::max((i<2?offsets[i]:0.80+(offsets[i]-0.80)*width)+toe+tilt*lean[i],previous+0.05);
        previous=offset;
        const double worn=1.0+noise(anchor*4.0f+Vector2(i*7,31))*0.10*lean[i];
        p[i]=road_geometry::world(anchor+outward*float(offset))+Vector3(0,1,0)*float(-0.025+height*profile[i]*worn);
    }
    return vertices;
}

inline bool bank_band(Object *tool,const PackedVector3Array &first,const PackedVector3Array &second,
                      Vector2 na,Vector2 nb) {
    if (!tool || !tool->is_class("SurfaceTool") || first.size()!=9 || second.size()!=9) return false;
    const Vector3 *rows[]={first.ptr(),second.ptr()};
    const Vector3 outside[]={road_geometry::world(na.normalized()),road_geometry::world(nb.normalized())};
    Vector3 normals[2][9];
    for (int row=0;row<2;++row) for (int k=0;k<9;++k) {
        if (k==0 || k==8) { normals[row][k]=Vector3(0,1,0);continue; }
        const Vector3 a=rows[row][k-1],b=rows[row][k+1];
        const double slope=(double(b.y)-a.y)/std::max(double(Vector2(double(b.x)-a.x,double(b.z)-a.z).length()),0.001);
        normals[row][k]=(Vector3(0,1,0)-outside[row]*float(slope)).normalized();
    }
    constexpr int sides[]={0,1,1,0,0,1},next[]={0,1,0,0,1,1};
    for (int band=0;band<8;++band) for (int j=0;j<6;++j) {
        const int row=sides[j],k=band+next[j];
        road_geometry::set_normal(tool,normals[row][k]);
        road_geometry::set_uv(tool,Vector2(-1.0,float(k)/8));
        road_geometry::add_vertex(tool,rows[row][k]);
    }
    return true;
}

struct VergeRing {
    std::array<Vector2,4> points;
    std::array<float,4> coverage;
    VergeRing(Vector2 anchor,Vector2 outward) {
        const double x=anchor.x,y=anchor.y;
        const double broad=std::sin(x*0.43+y*0.19), fine=std::sin(y*0.91-x*0.57);
        const double width=1.35+broad*0.20+fine*0.08+std::sin(x*2.1+y*1.7)*0.02;
        const double offsets[]={0.0,0.365,0.365+0.475+0.085*broad+0.04*fine,width};
        for (int i=0;i<4;++i) {
            points[i]=anchor+outward*float(offsets[i]);
            coverage[i]=float(offsets[i]/width);
        }
    }
};

inline Vector2 verge_gradient(Vector2 u,Vector2 v,Vector3 values,float determinant) {
    const double b=double(values.y)-values.x,c=double(values.z)-values.x;
    return Vector2(b*v.y-c*u.y,u.x*c-v.x*b)/determinant;
}

inline void verge_triangle(std::vector<road_geometry::Triangle> &out,Vector2 a,Vector2 b,Vector2 c,
                           Vector3 coverage,Vector3 heights) {
    const Vector2 u=b-a,v=c-a;
    const float determinant=u.cross(v);
    if (std::abs(determinant)<0.000001) return;
    auto &t=out.emplace_back();
    t.polygon.resize(3);
    Vector2 *p=t.polygon.ptrw(); p[0]=a;p[1]=b;p[2]=c;
    t.bounds=Rect2(a,Vector2()); t.bounds.expand_to(b);t.bounds.expand_to(c);
    t.gradient=verge_gradient(u,v,coverage,determinant);
    t.offset=double(coverage.x)-t.gradient.dot(a);
    t.has_height=true;
    t.height_gradient=verge_gradient(u,v,heights,determinant);
    t.height_offset=double(heights.x)-t.height_gradient.dot(a);
}

inline bool in_tiles(Rect2 bounds,const Dictionary &tiles) {
    const Vector2 end=bounds.position+bounds.size;
    for (int y=int(std::floor(-end.y/32.0));y<=int(std::floor(-bounds.position.y/32.0));++y)
        for (int x=int(std::floor(bounds.position.x/32.0));x<=int(std::floor(end.x/32.0));++x)
            if (tiles.has(Vector2i(x,y))) return true;
    return false;
}

inline Dictionary verge_samples(const PackedVector2Array &edges,const Dictionary &tiles,Object *geometry,
                                const Callable &cancelled) {
    using road_geometry::Clip;
    if (!geometry || edges.size()%4 || edges.size()>1000000) return {};
    road_geometry::Stop stop{cancelled};
    std::vector<road_geometry::Triangle> triangles;
    triangles.reserve(edges.size()/4*6);
    const Vector2 *points=edges.ptr();
    constexpr float heights[]={0.027f,0.027f,-0.038f,-0.038f};
    for (int64_t i=0;i<edges.size();i+=4) {
        if (stop.check()) return {};
        const VergeRing a(points[i],points[i+2]),b(points[i+1],points[i+3]);
        for (int k=0;k<3;++k) {
            verge_triangle(triangles,a.points[k],b.points[k+1],b.points[k],
                Vector3(a.coverage[k],b.coverage[k+1],b.coverage[k]),Vector3(heights[k],heights[k+1],heights[k]));
            verge_triangle(triangles,a.points[k],a.points[k+1],b.points[k+1],
                Vector3(a.coverage[k],a.coverage[k+1],b.coverage[k+1]),Vector3(heights[k],heights[k+1],heights[k+1]));
        }
    }
    Clip clip;clip.geometry=geometry;clip.stop=&stop;clip.cell_size=1.0;clip.triangles.reserve(triangles.size());
    // Preserve source order and all cutters which intersect a target triangle.
    std::vector<uint8_t> selected(triangles.size(),tiles.is_empty());
    if (!tiles.is_empty()) {
        std::map<std::pair<int,int>,std::vector<Rect2>> targets;
        for (size_t i=0;i<triangles.size();++i) {
            if (stop.check()) return {};
            const Rect2 bounds=triangles[i].bounds;
            if (!(selected[i]=in_tiles(bounds,tiles))) continue;
            const auto r=Clip::rectangle(bounds);
            for (int y=r[1];y<=r[3];++y) for (int x=r[0];x<=r[2];++x) targets[{x,y}].push_back(bounds);
        }
        for (size_t i=0;i<triangles.size();++i) {
            if (selected[i]) continue;
            const Rect2 bounds=triangles[i].bounds;
            const auto r=Clip::rectangle(bounds);
            for (int y=r[1];y<=r[3] && !selected[i];++y) for (int x=r[0];x<=r[2] && !selected[i];++x) {
                auto found=targets.find({x,y});
                if (found!=targets.end()) for (const Rect2 &target:found->second)
                    if (target.intersects(bounds)) { selected[i]=true;break; }
            }
        }
    }
    for (size_t i=0;i<triangles.size();++i) {
        if (stop.check()) return {};
        if (selected[i] && !clip.add_triangle(std::move(triangles[i]))) return {};
    }
    return road_geometry::collect_loaded(clip,true,geometry,stop);
}

inline int verge(Object *tool, const PackedVector2Array &points, const PackedVector2Array &uvs, const Callable &cancelled) {
    if (!tool || !tool->is_class("SurfaceTool") || points.size() != uvs.size() || points.size() % 3) return -1;
    const Vector2 *p = points.ptr(), *data = uvs.ptr();
    int64_t next_check = cancelled.is_valid() ? 0 : points.size();
    for (int64_t i = 0; i < points.size(); i += 3) {
        if (next_check < i+3) { if (bool(cancelled.call())) return next_check; next_check += 128; }
        const Vector2 u = p[i+1] - p[i], v = p[i+2] - p[i];
        const double area = std::abs(double(u.x)*v.y - double(u.y)*v.x);
        const double longest = std::max({u.length(), v.length(), (p[i+2]-p[i+1]).length()});
        if (area <= longest * 0.00001) continue;
        Vector3 corners[3];
        for (int n = 0; n < 3; ++n)
            corners[n] = Vector3(p[i+n].x, 0, -p[i+n].y) + Vector3(0,1,0) * data[i+n].x;
        Vector3 normal = (corners[2]-corners[0]).cross(corners[1]-corners[0]).normalized();
        if (normal.y < 0) normal = -normal;
        road_geometry::set_normal(tool,normal);
        road_geometry::set_color(tool,Color(1,1,1,1));
        for (int n = 0; n < 3; ++n) {
            road_geometry::set_uv(tool,Vector2(0,data[i+n].y));
            road_geometry::add_vertex(tool,corners[n]);
        }
    }
    return points.size();
}
}
