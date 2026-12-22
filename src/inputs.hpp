#pragma once
#include "obj.hpp"
#include "chairs.hpp"
#include "newsprint.hpp"
#include "portrait.hpp"
#include <cstring>
#include "assets.hpp"
#include <cstdint>

namespace film {
using namespace nesting;
constexpr unsigned width=3840,height=2160;
constexpr size_t rawBytes=size_t(width)*height*3;
constexpr int checkpoints[3]={0,168,239};
struct alignas(16) F4 {float x,y,z,w;};
struct alignas(16) U4 {uint32_t x,y,z,w;};
struct Point {F4 p,n,uv;};
struct Triangle {Point a,b,c;};
struct Params {
    F4 eye,forward,right,up,center;
    F4 pos[5],feet[5],blocks[8];
    U4 extent;
};
static_assert(sizeof(Params)==24*16 && sizeof(Triangle)==144 && sizeof(room::Texel)==16);
inline F4 pack(V a,float w=0){return {a.x,a.y,a.z,w};}
inline void appendMesh(std::vector<Triangle>& v,const Mesh& mesh,int part){
    for(const Tri& t:mesh){
        auto packPoint=[&](const Vertex& a){return Point{pack(a.p,part),pack(a.n,int(t.mat)),pack(a.uv)};};
        v.push_back({packPoint(t.a),packPoint(t.b),packPoint(t.c)});
    }
}
constexpr int frameCount=240;
constexpr size_t videoBytes=size_t(width)*height*3/2;
using Passes=std::array<Params,3>;
using Timeline=std::vector<Passes>;

// Keep the same order of arithmetic as v6 Lights, even for displaced caps.
// Only five mesh scans per load. Per pose, translate the feet and blockers.
struct LightCache {
    std::array<Bounds,partCount> bounds;
    explicit LightCache(const Scene& s)
        :bounds{Bounds(s[0]),Bounds(s[1]),Bounds(s[2]),Bounds(s[3]),Bounds(s[4])}{}
    void fill(const Frame& f,Params& s)const{
        unsigned j=0;
        for(int i=0;i<partCount;++i){
            const auto& b=bounds[i];
            const V base=f.pos[i]+V{0,b.lo,0};
            s.pos[i]=pack(f.pos[i]);
            s.feet[i]=pack(base,b.foot);
            const float h=b.hi-b.lo;
            auto add=[&](float y,float r){
                require(j<8,"Blocker overflow");
                s.blocks[j++]=pack(base+V{0,y*h,0},r*b.width);
            };
            if(i==4){add(.295f,.97f);add(.773f,.69f);}
            else if(i%2==0){add(.188f,.91f);add(.63f,.70f);}
            else add(.55f,.905f);
        }
        require(j==8,"Blocker count changed");
    }
};
inline Scene readScene(){
    verifyAssets();
    return importScene("assets/models");
}
struct Inputs {
    Scene scene;
    PaintLayer paint;
    room::Varnish timber;
    gazette::Sheet gazette;
    std::vector<Triangle> dolls,furniture;
    Timeline uniforms;
    explicit Inputs(bool wholeFilm=false)
        :scene(readScene()){
        paint.read("build/portrait.pam");
        std::ifstream in("assets/frames.csv");
        const auto fs=poses(in);
        require(fs.size()==frameCount && paint.w==4096 && paint.h==2048,"Wrong v6 inputs");
        for(int i=0;i<5;i++)appendMesh(dolls,scene[i],i);
        appendMesh(furniture,room::chairs(),0);
        require(dolls.size()==171200 && furniture.size()==10656,"Unexpected triangle counts");
        require(timber.mip.size()==9 && gazette.levels.size()==9,"Unexpected mip count");
        const LightCache lights(scene);
        uniforms.resize(wholeFilm?frameCount:3);
        for(size_t i=0;i<uniforms.size();i++){
            const auto& f=fs[wholeFilm?i:checkpoints[i]];
            Params common{};
            lights.fill(f,common);
            for(unsigned pass=0;pass<3;pass++){
                unsigned w=pass==1?512:pass==2?1024:width*2,h=w*9/16;
                auto& s=uniforms[i][pass];
                s=common;
                Camera cam(f,w,h);
                if(pass==1){cam.eye.y*=-1;cam.forward.y*=-1;cam.up.y*=-1;cam.right.y*=-1;}
                s.eye=pack(cam.eye);s.forward=pack(cam.forward);s.right=pack(cam.right);s.up=pack(cam.up);
                s.center={cam.cx,cam.cy,cam.focal,smooth(3.32f,1.31f,len(f.look-f.eye))};
                s.extent={w,h,unsigned(pass==2?furniture.size():dolls.size()),pass};
            }
        }
    }
};
} // namespace film
