#pragma once
#include "scene.hpp"
#include <cstdint>

namespace nesting::room {
constexpr float left=-1.66f,right=3.10f,back=-2.14f,front=.445f;
constexpr float footLevel=-2.18f,wallZ=-9.65f;
constexpr float tw=right-left, td=front-back;
inline float random2(int x,int y) {
    uint32_t n=uint32_t(x)*2654435761u+uint32_t(y)*2246822519u;
    n^=n>>16; n*=0x7feb352du; n^=n>>15; n*=0x846ca68bu; n^=n>>16;
    return float(n>>8)*(1.f/16777216);
}
inline float noise(float x,float y) {
    int a=int(std::floor(x)),b=int(std::floor(y));
    float u=smooth(0,1,x-a),v=smooth(0,1,y-b);
    return 2*mix(mix(random2(a,b),random2(a+1,b),u),
                 mix(random2(a,b+1),random2(a+1,b+1),u),v)-1;
}
inline float frac(float x){return x-std::floor(x);}

// Flat-sawn cherry. The field varies slowly along the table length and
// follows different parts of an eccentric growth-ring section in each board.
inline V cherry(float x,float z) {
    float crossBoard=z*3.58f;
    int i=int(crossBoard);
    float v=frac(crossBoard);
    float X=x+random2(i,37)*12;
    float wave=.064f*noise(X*1.6f,i*13.2f+4*v)+.033f*noise(X*5.8f,i+v*6);
    float y=v-.32f-.48f*random2(i,4)+.14f*noise(X*1.25f,i*.54f)+wave*.36f;
    float trunk=.19f+.18f*noise(X*1.24f,i*1.33f)+.052f*noise(X*3,i*16);
    float g=std::sqrt(y*y+trunk*trunk)+.06f*wave;
    float flow=g+.0028f*noise(12*X,16*v)+.0017f*noise(35*X,62*v);
    float rings=flow*(16.5f+random2(i,49)*6)+.25f*noise(X*8,flow*27);
    float pore=smooth(.59f,1.f,std::cos(rings*2*pi));
    float grain=.16f*noise(X*2.6f,flow*23)+.12f*noise(X*8,115*flow)
               +.09f*noise(X*39,192*(y+wave*.02f))+.05f*noise(136*x,688*z);
    float body=.97f+.37f*(random2(i,7)-.5f)+.21f*noise(X*.82f,flow*3.7f)
              +.16f*noise(1.9f*X,flow*12)+grain-.23f*pore;
    float joint=1-.12f*smooth(.006f,0,std::min(v,1-v));
    body=std::max(.23f,body*joint);
    return V{.232f,.062f,.028f}*body*V{1,1+.28f*(body-1),1+.41f*(body-1)};
}

// Pre-filter the varnish and fine wear once, in table coordinates. Each
// texel stores the linear albedo and a small roughness perturbation.
struct Texel {
    V c{}; float wear=0;
    Texel operator+(Texel x) const {return {c+x.c,wear+x.wear};}
    Texel operator-(Texel x) const {return {c-x.c,wear-x.wear};}
    Texel operator*(float x) const {return {c*x,wear*x};}
};
struct Level {
    int w,h;
    std::vector<Texel> tex;
    Level(int width,int height):w(width),h(height),tex(size_t(width)*height) {}
};
struct Varnish {
    std::vector<Level> mip;
    Varnish() {
        mip.emplace_back(3072,1664);
        Level& l=mip.front();
        for(int j=0;j<l.h;++j) for(int i=0;i<l.w;++i) {
            float x=tw*i/(l.w-1),z=td*j/(l.h-1);
            l.tex[j*l.w+i]={cherry(x,z),.30f*noise(x*9,z*14)+.17f*noise(x*31,z*83)
                              +.22f*noise(x*5,z*210)+.16f*(random2(i,j)-.5f)};
        }
        // Short, pale scuffs with tapered tips and a few hairline arcs.
        for(int s=0;s<4400;++s) {
            float x=l.w*random2(s,3),y=l.h*random2(s,8);
            float angle=2*pi*random2(s,2),dx=std::cos(angle),dy=std::sin(angle);
            float t=random2(s,11);
            int length=2+int(34*t*t*t*t)+(s<95?int(121*t):0);
            float contrast=(.045f+.32f*random2(s,12))*(s<95?.34f:1.f);
            float bend=random2(s,41)-.5f;
            for(int k=0;k<length;++k) {
                float q=float(k)/length;
                int i=int(x+k*dx),j=int(y+k*dy+bend*k*q*.25f);
                if(i<0||j<0||i>=l.w||j>=l.h) continue;
                float a=contrast*std::sin(q*pi)*(.48f+.52f*random2(k,s));
                Texel& p=l.tex[j*l.w+i];
                p.c=mix(p.c,V{.82f,.51f,.285f},a);
                p.wear+=a;
            }
        }
        while(mip.back().h>=8) {
            auto& src=mip.back();
            Level result(src.w/2,src.h/2);
            for(int y=0;y<result.h;++y) for(int x=0;x<result.w;++x) {
                auto p=&src.tex[(2*y)*src.w+2*x];
                result.tex[y*result.w+x]=(p[0]+p[1]+p[src.w]+p[src.w+1])*.25f;
            }
            mip.push_back(std::move(result));
        }
    }
};
} // namespace nesting::room
