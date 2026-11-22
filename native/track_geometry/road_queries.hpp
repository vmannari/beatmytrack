// Original preparation-only ports of RoadGateCoverage.spans and the asphalt
// edge probe loop. Keep the complete search, original intervals, thresholds and
// engine containment tests; there is no reduced-detail or approximate path.
#include <unordered_set>
namespace road_queries {
using Polygon=PackedVector2Array;
inline uint64_t tag(int x,int y) {return (uint64_t(uint32_t(x))<<32)|uint32_t(y);}
inline Vector2 unsupported() {return Vector2(std::numeric_limits<real_t>::quiet_NaN(),std::numeric_limits<real_t>::quiet_NaN());}
inline Vector2 coverage(const Array &polygons,const Dictionary &bins,double reach,Vector2 center,Vector2 direction,Vector2 raster) {
    if (!center.is_finite() || !direction.is_finite() || !raster.is_finite() || !std::isfinite(reach) || reach<0.0 || reach>262144.0) return unsupported();
    if (raster.x<0.0f || raster.y<0.0f) return unsupported();
    Vector2 normal=direction.orthogonal();
    std::vector<Vector2> intervals{Vector2(-raster.x,raster.y)};
    std::vector<int> candidates;
    std::unordered_set<uint64_t> visited;
    std::unordered_set<int> seen;
    int limit=int(std::ceil(reach/(8.0*0.5)));
    for (int step=-limit;step<=limit;++step) {
        checkpoint_geometry::Cell key;
        if (!checkpoint_geometry::cell(center+normal*real_t(step)*real_t(8.0)*real_t(0.5),key)) return unsupported();
        for (int y=-1;y<=1;++y) for (int x=-1;x<=1;++x) {
            int cx=key.first+x,cy=key.second+y;
            if (!visited.insert(tag(cx,cy)).second) continue;
            Variant value=bins.get(Vector2i(cx,cy),PackedInt32Array());
            if (value.get_type()!=Variant::PACKED_INT32_ARRAY) return unsupported();
            PackedInt32Array indices=value;
            for (int i=0;i<indices.size();++i) if (seen.insert(indices[i]).second) candidates.push_back(indices[i]);
        }
    }
    for (int index:candidates) {
        if (index<0 || index>=polygons.size() || polygons[index].get_type()!=Variant::PACKED_VECTOR2_ARRAY) return unsupported();
        Polygon polygon=polygons[index];
        double low=std::numeric_limits<double>::infinity(),high=-std::numeric_limits<double>::infinity();
        for (int i=0;i<polygon.size();++i) {
            Vector2 a=polygon[i]-center,b=polygon[(i+1)%polygon.size()]-center;
            if (!a.is_finite() || !b.is_finite()) return unsupported();
            double before=a.dot(direction),after=b.dot(direction);
            if (std::abs(before)<0.00001) {double lateral=a.dot(normal);low=std::min(low,lateral);high=std::max(high,lateral);}
            if ((before<0.0 && after>0.0) || (before>0.0 && after<0.0)) {
                double lateral=a.lerp(b,real_t(-before/(after-before))).dot(normal);
                low=std::min(low,lateral);high=std::max(high,lateral);
            }
        }
        if (high>=low) intervals.emplace_back(real_t(low),real_t(high));
    }
    std::sort(intervals.begin(),intervals.end(),[](Vector2 a,Vector2 b){return a.x<b.x;});
    Vector2 connected=intervals[0];
    for (Vector2 interval:intervals) {
        if (double(interval.x)>double(connected.y)+0.0001) {
            if (connected.x<=0.0f && connected.y>=0.0f) break;
            connected=interval;
        } else connected.y=std::max(connected.y,interval.y);
    }
    // Only zero boundary results expose signed-zero/equal-key choices in the
    // original script sort/min/max. A zero raster seed can still grow into an
    // ordinary road span, so retain that fast path and replay ambiguous results.
    if (!(connected.x<0.0f && connected.y>0.0f)) return unsupported();
    return Vector2(-connected.x,connected.y);
}
struct Floors {
    std::vector<Polygon> polygons;
    std::map<std::pair<int,int>,std::vector<int>> bins;
    bool load(const Array &input,const Dictionary &index) {
        for (int i=0;i<input.size();++i) {
            if (input[i].get_type()!=Variant::PACKED_VECTOR2_ARRAY) return false;
            Polygon polygon=input[i];
            if (polygon.size()<3) return false;
            for (int p=0;p<polygon.size();++p) if (!polygon[p].is_finite()) return false;
            polygons.push_back(polygon);
        }
        Array keys=index.keys();
        for (int i=0;i<keys.size();++i) {
            if (keys[i].get_type()!=Variant::VECTOR2I || index[keys[i]].get_type()!=Variant::ARRAY) return false;
            Vector2i key=keys[i];Array entries=index[keys[i]];
            auto &cell=bins[{key.x,key.y}];
            for (int j=0;j<entries.size();++j) {
                if (entries[j].get_type()!=Variant::INT) return false;
                int64_t slot=entries[j];if (slot<0 || slot>=int64_t(polygons.size())) return false;
                cell.push_back(int(slot));
            }
        }
        return true;
    }
    bool contains(Vector2 point,Object *geometry,bool &valid) const {
        // RoadSurfaceHeight uses scalar double divisions, whereas coverage
        // uses rounded Vector2 division. Keep each original boundary.
        double x=std::floor(double(point.x)/8.0),y=std::floor(double(point.y)/8.0);
        if (!point.is_finite() || std::abs(x)>100000000 || std::abs(y)>100000000) {valid=false;return false;}
        auto found=bins.find({int(x),int(y)});
        if (found!=bins.end()) for (int slot:found->second) if (road_geometry::contains(geometry,point,polygons[slot])) return true;
        return false;
    }
};
inline Dictionary edges(const Array &selected,const Array &miters,const Array &floor_polygons,const Dictionary &floor_bins,double top,Object *geometry,const Callable &bridge_probe) {
    if (!geometry || selected.size()!=miters.size() || !std::isfinite(top)) return {};
    Floors floors;if (!floors.load(floor_polygons,floor_bins)) return {};
    PackedVector3Array ends,outwards;bool valid=true;
    const Vector3 up(0,1,0);
    for (int slot=0;slot<selected.size();++slot) {
        if (selected[slot].get_type()!=Variant::PACKED_VECTOR2_ARRAY || miters[slot].get_type()!=Variant::PACKED_VECTOR2_ARRAY) return {};
        Polygon polygon=selected[slot],offsets=miters[slot];
        if (polygon.size()<3 || polygon.size()!=offsets.size()) return {};
        for (int i=0;i<polygon.size();++i) if (!polygon[i].is_finite() || !offsets[i].is_finite()) return {};
        for (int i=0;i<polygon.size();++i) {
            Vector2 a=polygon[i],b=polygon[(i+1)%polygon.size()],ma=offsets[i],mb=offsets[(i+1)%polygon.size()];
            Vector2 outward=(b-a).normalized().orthogonal();
            if (road_geometry::contains(geometry,(a+b)*real_t(0.5)+outward*real_t(0.003),polygon)) outward=-outward;
            double count=std::ceil(double(a.distance_to(b))/0.20);
            if (!std::isfinite(count) || count>1048576) return {};
            int steps=std::max(1,int(count));
            for (int step=0;step<steps;++step) {
                double first=double(step)/steps,last=double(step+1)/steps;
                Vector2 p=a.lerp(b,real_t(first)),q=a.lerp(b,real_t(last));
                Vector2 probe=(p+q)*real_t(0.5)+outward*real_t(0.003);
                bool covered=floors.contains(probe,geometry,valid);
                if (!valid) return {};
                if (covered || (bridge_probe.is_valid() && bool(bridge_probe.call(probe)))) continue;
                ends.append(road_geometry::world(p)+up*real_t(top));ends.append(road_geometry::world(q)+up*real_t(top));
                outwards.append(road_geometry::world(ma.lerp(mb,real_t(first))));outwards.append(road_geometry::world(ma.lerp(mb,real_t(last))));
                if (ends.size()>2097152) return {};
            }
        }
    }
    Dictionary result;result["ends"]=ends;result["outwards"]=outwards;return result;
}
}
