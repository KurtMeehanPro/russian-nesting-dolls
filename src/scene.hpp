#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <fstream>
#include <limits>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

namespace nesting {
constexpr float pi = 3.14159265359f;
constexpr int partCount = 5;
using std::string;
constexpr std::array<const char*,partCount> names{
    "outer_top","outer_bottom","middle_top","middle_bottom","inner"};
struct V {
    float x=0, y=0, z=0;
    V operator+(V b) const {return {x+b.x,y+b.y,z+b.z};}
    V operator-(V b) const {return {x-b.x,y-b.y,z-b.z};}
    V operator*(float s) const {return {x*s,y*s,z*s};}
    V operator*(V b) const {return {x*b.x,y*b.y,z*b.z};}
    V operator/(float s) const {return *this*(1.f/s);}
};
inline float dot(V a,V b) {return a.x*b.x+a.y*b.y+a.z*b.z;}
inline V cross(V a,V b) {return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
inline float len(V a) {return std::sqrt(dot(a,a));}
inline V unit(V a) {return a/std::max(len(a),1.e-12f);}
inline float sat(float x) {return std::clamp(x,0.f,1.f);}
inline float smooth(float a,float b,float x) {float u=sat((x-a)/(b-a)); return u*u*(3-2*u);}
template<class T> T mix(T a,T b,float v) {return a+(b-a)*v;}
inline void require(bool ok, const string& error) {if(!ok) throw std::runtime_error(error);}
struct Vertex {V p,n,uv;};
enum Material { Portrait, Wood, Endgrain };
struct Tri {Vertex a,b,c; Material mat=Portrait;};
using Mesh = std::vector<Tri>;
using Scene = std::array<Mesh,partCount>;
struct Frame {
    V eye,look;
    float fov=28;
    std::array<V,partCount> pos{};
};
inline std::vector<Frame> poses(std::istream& file) {
    std::vector<Frame> frames;
    string line;
    int row=0;
    while(std::getline(file,line)) {
        ++row;
        if (line.find_first_not_of(" \r\t")==string::npos || line[0]=='#') continue;
        if (frames.empty() && line.rfind("frame,",0)==0) continue;
        string msg="Expected frame, eye, look, vertical FOV and five translations on CSV row "+std::to_string(row);
        require(std::count(line.begin(),line.end(),',')==22,msg);
        std::replace(line.begin(),line.end(),',',' ');
        std::istringstream in(line);
        int idx=-1;
        in>>idx;
        require(idx==int(frames.size()),"CSV must be numbered from 0, in order, at row "+std::to_string(row));
        auto number=[&](){float n;require(bool(in>>n)&&std::isfinite(n),msg);return n;};
        auto point=[&](){return V{number(),number(),number()};};
        Frame f;
        f.eye=point(); f.look=point(); f.fov=number();
        for(auto& p:f.pos) p=point();
        string extra;
        require(!(in>>extra),msg);
        frames.push_back(f);
    }
    require(!frames.empty(),"Empty frame CSV");
    return frames;
}


struct Camera {
    V eye,forward,right,up;
    float cx,cy,focal;
    Camera(const Frame& f,int w,int h) : eye(f.eye),cx(w*.5f),cy(h*.5f) {
        forward=unit(f.look-eye); right=unit(cross(forward,{0,1,0})); up=cross(right,forward);
        require(len(right)>.99f && f.fov>1 && f.fov<175 && eye.y>0,"Invalid camera");
        focal=cy/std::tan(f.fov*pi/360);
    }
};

struct Bounds {
    float lo=1e7f, hi=-1e7f, width=0, foot=0;
    explicit Bounds(const Mesh& mesh) {
        for(const auto& t:mesh) for(auto p:{t.a.p,t.b.p,t.c.p}) {
            lo=std::min(lo,p.y); hi=std::max(hi,p.y);
            width=std::max(width,std::sqrt(p.x*p.x+p.z*p.z));
        }
        for(const auto& t:mesh) for(auto p:{t.a.p,t.b.p,t.c.p}) {
            if(p.y<=lo+.001f*(hi-lo)) foot=std::max(foot,std::sqrt(p.x*p.x+p.z*p.z));
        }
    }
};
} // namespace nesting
