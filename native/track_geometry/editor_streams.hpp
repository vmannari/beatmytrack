// Original exact ports of the editor's stream-copy loops. No GPU resources.
#include <godot_cpp/variant/packed_byte_array.hpp>
namespace editor_streams {
template<class Packed> Variant select(const Variant &input,const std::vector<int> &indices,int stride) {
    Packed source=input, output; output.resize(int64_t(indices.size())*stride);
    auto *destination=output.ptrw(); const auto *values=source.ptr();
    int64_t cursor=0;
    for (int index:indices) for (int component=0;component<stride;++component)
        destination[cursor++]=values[int64_t(index)*stride+component];
    return output;
}
inline int length(const Variant &value) {
    switch(value.get_type()) {
        case Variant::PACKED_VECTOR3_ARRAY:return PackedVector3Array(value).size();
        case Variant::PACKED_VECTOR2_ARRAY:return PackedVector2Array(value).size();
        case Variant::PACKED_COLOR_ARRAY:return PackedColorArray(value).size();
        case Variant::PACKED_FLOAT32_ARRAY:return PackedFloat32Array(value).size();
        case Variant::PACKED_FLOAT64_ARRAY:return PackedFloat64Array(value).size();
        case Variant::PACKED_INT32_ARRAY:return PackedInt32Array(value).size();
        case Variant::PACKED_BYTE_ARRAY:return PackedByteArray(value).size();
        default:return -1;
    }
}
inline Variant copy(const Variant &value,const std::vector<int> &indices,int stride) {
    switch(value.get_type()) {
        case Variant::PACKED_VECTOR3_ARRAY:return select<PackedVector3Array>(value,indices,stride);
        case Variant::PACKED_VECTOR2_ARRAY:return select<PackedVector2Array>(value,indices,stride);
        case Variant::PACKED_COLOR_ARRAY:return select<PackedColorArray>(value,indices,stride);
        case Variant::PACKED_FLOAT32_ARRAY:return select<PackedFloat32Array>(value,indices,stride);
        case Variant::PACKED_FLOAT64_ARRAY:return select<PackedFloat64Array>(value,indices,stride);
        case Variant::PACKED_INT32_ARRAY:return select<PackedInt32Array>(value,indices,stride);
        case Variant::PACKED_BYTE_ARRAY:return select<PackedByteArray>(value,indices,stride);
        default:return Variant();
    }
}
inline Array split(const Array &arrays,double tile_size) {
    if (arrays.size()!=13 || arrays[0].get_type()!=Variant::PACKED_VECTOR3_ARRAY || !(tile_size>0)) return {};
    PackedVector3Array vertices=arrays[0];
    if (vertices.is_empty()) return {};
    PackedInt32Array indices;
    if (arrays[12].get_type()==Variant::PACKED_INT32_ARRAY) indices=arrays[12];
    bool indexed=!indices.is_empty(); int count=indexed?indices.size():vertices.size();
    if (count%3!=0) return {};
    for (int channel=0;channel<12;++channel) {
        if (arrays[channel].get_type()==Variant::NIL) continue;
        int size=length(arrays[channel]);
        if (size<0 || size%vertices.size()!=0) return {};
    }
    std::map<std::pair<int,int>,int> lookup;
    std::vector<std::vector<int>> tiles;
    for (int first=0;first<count;first+=3) {
        Vector3 center;
        for (int cursor=first;cursor<first+3;++cursor) {
            int index=indexed?indices[cursor]:cursor;
            if (index<0 || index>=vertices.size()) return {};
            center+=vertices[index];
        }
        center/=3.0f;
        std::pair<int,int> tile{int(std::floor(double(center.x)/tile_size)),int(std::floor(double(center.z)/tile_size))};
        auto found=lookup.find(tile); int slot;
        if (found==lookup.end()) {slot=tiles.size();lookup[tile]=slot;tiles.emplace_back();}
        else slot=found->second;
        for (int cursor=first;cursor<first+3;++cursor) tiles[slot].push_back(indexed?indices[cursor]:cursor);
    }
    Array result;
    for (const auto &tile:tiles) for (size_t first=0;first<tile.size();first+=12288) {
        std::vector<int> selected; PackedInt32Array mapped; std::map<int,int> remap;
        for (size_t cursor=first;cursor<std::min(first+12288,tile.size());++cursor) {
            int original=tile[cursor];
            if (!indexed) {selected.push_back(original);continue;}
            auto found=remap.find(original); int slot;
            if (found==remap.end()) {slot=selected.size();remap[original]=slot;selected.push_back(original);}
            else slot=found->second;
            mapped.append(slot);
        }
        Array part;part.resize(13);
        for (int channel=0;channel<12;++channel) if (arrays[channel].get_type()!=Variant::NIL)
            part[channel]=copy(arrays[channel],selected,length(arrays[channel])/vertices.size());
        if (indexed) part[12]=mapped;
        result.append(part);
    }
    return result;
}
inline bool append(Object *tool,const Array &arrays) {
    if (!tool || arrays.size()!=13 || arrays[0].get_type()!=Variant::PACKED_VECTOR3_ARRAY) return false;
    PackedVector3Array vertices=arrays[0], normals;
    PackedVector2Array uv,uv2;PackedColorArray colors;PackedInt32Array indices;
    if (arrays[1].get_type()==Variant::PACKED_VECTOR3_ARRAY) normals=arrays[1];
    if (arrays[3].get_type()==Variant::PACKED_COLOR_ARRAY) colors=arrays[3];
    if (arrays[4].get_type()==Variant::PACKED_VECTOR2_ARRAY) uv=arrays[4];
    if (arrays[5].get_type()==Variant::PACKED_VECTOR2_ARRAY) uv2=arrays[5];
    if (arrays[12].get_type()==Variant::PACKED_INT32_ARRAY) indices=arrays[12];
    for (int size:{int(normals.size()),int(colors.size()),int(uv.size()),int(uv2.size())})
        if (size!=0 && size!=vertices.size()) return false;
    for (int i=0;i<indices.size();++i) if (indices[i]<0 || indices[i]>=vertices.size()) return false;
    for (int cursor=0;cursor<(indices.is_empty()?vertices.size():indices.size());++cursor) {
        int i=indices.is_empty()?cursor:indices[cursor];
        if (i<0 || i>=vertices.size()) return false;
        if (!normals.is_empty()) road_geometry::set_normal(tool,normals[i]);
        if (!uv.is_empty()) road_geometry::set_uv(tool,uv[i]);
        if (!uv2.is_empty()) road_geometry::set_uv2(tool,uv2[i]);
        if (!colors.is_empty()) road_geometry::set_color(tool,colors[i]);
        road_geometry::add_vertex(tool,vertices[i]);
    }
    return true;
}

// Index identical input corners before uploading. A byte key preserves signed
// zero and every supplied attribute. Encoded normal/colour aliases can still
// be consolidated by the existing final GPU-format packer.
inline Array index_upload(const Array &arrays) {
    if (arrays.size()!=13 || arrays[0].get_type()!=Variant::PACKED_VECTOR3_ARRAY ||
        arrays[12].get_type()!=Variant::NIL) return {};
    const int count=length(arrays[0]);
    if (count<32 || count>16384) return {};
    std::array<PackedByteArray,12> bytes;
    std::array<int,12> stride{};
    int total=0;
    for (int slot=0;slot<12;++slot) {
        Variant field=arrays[slot];
        if (field.get_type()==Variant::NIL) continue;
        if (length(field)!=count) return {};
        switch(field.get_type()) {
            case Variant::PACKED_VECTOR3_ARRAY: bytes[slot]=PackedVector3Array(field).to_byte_array();break;
            case Variant::PACKED_VECTOR2_ARRAY: bytes[slot]=PackedVector2Array(field).to_byte_array();break;
            case Variant::PACKED_COLOR_ARRAY: bytes[slot]=PackedColorArray(field).to_byte_array();break;
            default:return {};
        }
        stride[slot]=bytes[slot].size()/count;total+=stride[slot];
    }
    std::vector<int> unique;
    std::unordered_map<std::string,int> seen;seen.reserve(count);
    PackedInt32Array corners;corners.resize(count);
    int32_t *indices=corners.ptrw();
    std::string key(total,'\0');
    for (int i=0;i<count;++i) {
        int offset=0;
        for (int k=0;k<12;++k) if (stride[k]) {
            std::memcpy(key.data()+offset,bytes[k].ptr()+i*stride[k],stride[k]);offset+=stride[k];
        }
        auto found=seen.emplace(key,int(unique.size()));
        if (found.second) unique.push_back(i);
        indices[i]=found.first->second;
    }
    // Positions alone already repay the index buffer, on every renderer.
    if ((count-int(unique.size()))*12<=2*count) return {};
    Array result;result.resize(13);
    for (int slot=0;slot<12;++slot) if (stride[slot]) result[slot]=copy(arrays[slot],unique,1);
    result[12]=corners;
    return result;
}
// Equal encoded vertices must have identical uncompressed positions and UVs.
// When these coincide, certify a separation greater than two quantization
// steps in a stored normal or colour channel. Ambiguous tiles use the GPU
// format packer, including any generated tangent data, as before.
inline bool upload_is_packed(const Array &arrays) {
    if (arrays.size()!=13 || arrays[0].get_type()!=Variant::PACKED_VECTOR3_ARRAY) return false;
    PackedVector3Array positions=arrays[0], normals=arrays[1];
    PackedColorArray colors=arrays[3];
    PackedVector2Array uv=arrays[4],uv2=arrays[5];
    const int count=positions.size();
    if (!count || count>16384) return false;
    for (int n:{int(normals.size()),int(colors.size()),int(uv.size()),int(uv2.size())})
        if (n!=0 && n!=count) return false;
    std::unordered_map<std::string,std::vector<int>> groups;
    groups.reserve(count);
    std::string key(12+(uv.is_empty()?0:8)+(uv2.is_empty()?0:8),'\0');
    for (int i=0;i<count;++i) {
        std::memcpy(key.data(),positions.ptr()+i,12);
        if (!uv.is_empty()) std::memcpy(key.data()+12,uv.ptr()+i,8);
        if (!uv2.is_empty()) std::memcpy(key.data()+key.size()-8,uv2.ptr()+i,8);
        auto &group=groups[key];
        for (int other:group) {
            if (!normals.is_empty() && normals[i].is_normalized() && normals[other].is_normalized()) {
                const Vector2 delta=(normals[i].octahedron_encode()-normals[other].octahedron_encode()).abs();
                if (std::max(delta.x,delta.y)>2.0/65535.0) continue;
            }
            if (!colors.is_empty()) {
                float distance=0;
                for (int c=0;c<4;++c) distance=std::max(distance,std::abs(
                    std::clamp(colors[i][c],0.0f,1.0f)-std::clamp(colors[other][c],0.0f,1.0f)));
                if (distance>2.0/255.0) continue;
            }
            return false;
        }
        group.push_back(i);
    }
    return true;
}
}
