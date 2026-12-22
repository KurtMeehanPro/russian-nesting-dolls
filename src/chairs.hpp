#pragma once
#include "chair_mesh.hpp"
#include "timber.hpp"

namespace nesting::room {
struct Placement {
    V p;
    float angle;
    V turn(V v) const {
        float c=std::cos(angle),s=std::sin(angle);
        return {v.x*c+v.z*s,v.y,v.z*c-v.x*s};
    }
};
constexpr Placement places[]={
    {{left-.18f,0,-1.12f},1.29f},
    {{.30f,0,back-.29f},-.081f},
    {{right+.19f,0,-1.04f},-1.34f}
};
inline const Mesh& chairs() {
    static const Mesh group=[]{
        Mesh model=chairModel(),result;
        result.reserve(model.size()*3);
        for(auto place:places) for(auto tri:model) {
            for(auto v:{&tri.a,&tri.b,&tri.c}) {
                v->p=place.p+place.turn(v->p);
                v->n=place.turn(v->n);
                v->uv.z+=place.p.x*31;
            }
            result.push_back(tri);
        }
        return result;
    }();
    return group;
}

} // namespace nesting::room
