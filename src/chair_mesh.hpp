#pragma once
#include "scene.hpp"

namespace nesting::room {
// One chair, facing +Z. The seat is centered on the origin in XZ.
inline Mesh chairModel() {
    Mesh out;
    out.reserve(3600);
    int part=0;
    // Sweep a round-edged rectangular section. A and B span the section,
    // with A cross B pointing in the direction of the long grain.
    auto rail=[&](V A,V B,float halfA,float halfB,float radius,float length,
                  int steps,auto center,auto scale) {
        constexpr int sides=16;
        using Ring=std::array<Vertex,sides>;
        Ring previous{};
        const V axis=cross(A,B);
        const float piece=float(part++);
        auto tri=[&](Vertex a,Vertex b,Vertex c){out.push_back({a,b,c,Wood});};
        float bevel=radius*.58f;
        for(int j=-1;j<=steps+1;++j) {
            const bool end=j<0 || j>steps;
            float t=j<0?0.f:j>steps?1.f:mix(bevel/length,1-bevel/length,float(j)/steps);
            Ring ring{};
            for(int i=0;i<sides;++i) {
                int quadrant=i/4;
                float angle=(quadrant+(i%4)/3.f)*(.5f*pi);
                float a=std::cos(angle),b=std::sin(angle);
                float u=(quadrant==0 || quadrant==3?1.f:-1.f)*(halfA-radius);
                float v=(quadrant<2?1.f:-1.f)*(halfB-radius);
                float r=radius-(end?bevel:0.f);
                V offset=A*(u+r*a)+B*(v+r*b);
                auto path=[&](float s){return center(s)+offset*scale(s);};
                V along=path(t+.0005f)-path(t-.0005f);
                V n=unit(cross(B*a-A*b,along));
                if(end) n=unit(n+axis*(j<0?-1.f:1.f));
                ring[i]={path(t),n,{u+r*a+.73f*(v+r*b),length*t,piece}};
            }
            for(int i=0;i<sides;++i) {
                int k=(i+1)%sides;
                if(j>=0) {
                    tri(previous[i],previous[k],ring[k]);
                    tri(previous[i],ring[k],ring[i]);
                }
                if(end) {
                    Vertex first=ring[i],second=ring[k];
                    first.n=second.n=axis*(j<0?-1.f:1.f);
                    if(j<0) std::swap(first,second);
                    tri({center(t),first.n,{0,length*t,piece}},first,second);
                }
            }
            previous=ring;
        }
    };
    constexpr V X{1,0,0},Y{0,1,0},Z{0,0,1},minusZ{0,0,-1};
    auto fixed=[](float){return 1.f;};
    // The back curves around the sitter. The crest dips a little at center.
    rail(Y,Z,.143f,.066f,.029f,1.39f,18,[](float t) {
        float x=1.39f*(t-.5f);
        return V{x,.622f+.047f*x*x,-.749f+.215f*x*x};
    },fixed);
    // Uprights flare gently toward the crest. The slats meet the same arc.
    for(float side:{-1.f,1.f}) {
        rail(X,minusZ,.053f,.052f,.009f,1.45f,5,[=](float t) {
            return V{side*(.56f+.064f*t),-.916f+1.45f*t,-.562f-.105f*t*t};
        },fixed);
        for(float slot:{.125f,.375f}) {
            rail(X,minusZ,.030f,.025f,.006f,1.392f,5,[=](float t) {
                float x=side*slot*(.88f+.12f*t);
                return V{x,-.87f+1.392f*t,-.597f-.152f*t*t+.215f*x*x};
            },fixed);
        }
    }
    rail(X,Y,.69f,.053f,.032f,1.32f,3,[](float t){
        return V{0,-.863f,1.32f*(t-.5f)};
    },fixed);
    for(float side:{-1.f,1.f}) {
        for(float depth:{-1.f,1.f}) {
            rail(X,minusZ,.062f,.061f,.008f,1.295f,2,[=](float t) {
                return V{side*(.56f+.028f*(1-t)),-2.18f+1.295f*t,
                         depth*(.562f+(depth<0?.105f:.029f)*(1-t))};
            },[](float t){return .71f+.29f*t;});
        }
        rail(X,Y,.04f,.078f,.006f,1.11f,1,[=](float t) {
            return V{.56f*side,-.981f,(t-.5f)*1.11f};
        },fixed);
        rail(Y,Z,.078f,.04f,.006f,1.11f,1,[=](float t) {
            return V{(t-.5f)*1.11f,-.981f,.562f*side};
        },fixed);
    }
    return out;
}
} // namespace nesting::room
