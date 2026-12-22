#pragma once
#include "scene.hpp"
#include <cstdlib>

namespace nesting {
// OBJ positions, UVs and normals use independent one-based or relative indices.
inline size_t objIndex(const string& part, size_t size) {
    char* end=nullptr;
    long i=std::strtol(part.c_str(),&end,10);
    if(!i || *end || i>long(size) || i< -long(size))
        throw std::runtime_error("invalid OBJ index '"+part+"'");
    return size_t(i>0?i-1:long(size)+i);
}
inline void readObj(Scene& scene, std::istream& file, int id) {
    std::vector<V> p,n,uv;
    int lineNo=0;
    Material mat=Portrait;
    string line;
    try {
        while(std::getline(file,line)) {
            ++lineNo;
            std::istringstream in(line);
            string kind;
            if(!(in>>kind) || kind.front()=='#') continue;
            if(kind=="v" || kind=="vt" || kind=="vn") {
                V a;
                in>>a.x>>a.y;
                if(kind!="vt") in>>a.z;
                if(!in || !std::isfinite(dot(a,a))) throw std::runtime_error("invalid vertex data");
                if(kind=="vn") {
                    if(len(a)<1.e-8f) throw std::runtime_error("zero normal");
                    n.push_back(unit(a));
                } else if(kind=="vt") uv.push_back(a);
                else p.push_back(a);
            } else if(kind=="usemtl") {
                string name; in>>name;
                mat=name=="wood"?Wood:name=="endgrain"?Endgrain:Portrait;
            } else if(kind=="f") {
                Vertex verts[3];
                for(Vertex& v:verts) {
                    string s; in>>s;
                    auto i=s.find('/'),j=s.rfind('/');
                    if(i==string::npos || j==i || j==i+1)
                        throw std::runtime_error("expected three v/vt/vn corners");
                    v.p=p[objIndex(s.substr(0,i),p.size())];
                    v.uv=uv[objIndex(s.substr(i+1,j-i-1),uv.size())];
                    v.n=n[objIndex(s.substr(j+1),n.size())];
                }
                string extra;
                if(in>>extra && extra.front()!='#') throw std::runtime_error("triangulate OBJ before importing");
                scene[id].push_back({verts[0],verts[1],verts[2],mat});
            }
        }
    } catch(const std::exception& e) {
        throw std::runtime_error("line "+std::to_string(lineNo)+": "+e.what());
    }
}
inline Scene importScene(const string& dir) {
    Scene scene;
    for(int i=0;i<partCount;++i) {
        string path=dir+"/"+names[i]+".obj";
        std::ifstream file(path);
        require(bool(file),"Cannot open "+path);
        try {readObj(scene,file,i);}
        catch(const std::exception& e) {throw std::runtime_error(path+": "+e.what());}
        require(!scene[i].empty(),string("Missing or empty mesh: ")+names[i]);
    }
    return scene;
}
} // namespace nesting
