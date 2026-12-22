#pragma once
#include "scene.hpp"
#include <cstdint>
namespace nesting {
// Straight alpha, sRGB. Premultiplication for filtering happens in the shader.
struct PaintLayer {
    int w=0,h=0;
    std::vector<uint8_t> rgba;
    void read(const string& path) {
        std::ifstream input(path,std::ios::binary);
        string line,tuple;
        int depth=0,max=0;
        require(bool(std::getline(input,line)) && line=="P7","Expected RGBA PAM: "+path);
        while(std::getline(input,line) && line!="ENDHDR") {
            std::istringstream row(line);
            string key;
            row>>key;
            if(key=="WIDTH") row>>w;
            if(key=="HEIGHT") row>>h;
            if(key=="DEPTH") row>>depth;
            if(key=="MAXVAL") row>>max;
            if(key=="TUPLTYPE") row>>tuple;
        }
        require(input && w>1 && h>1 && w<=16384 && h<=16384 &&
            depth==4 && max==255 && tuple=="RGB_ALPHA","Invalid RGBA PAM header: "+path);
        rgba.resize(size_t(w)*h*4);
        require(bool(input.read(reinterpret_cast<char*>(rgba.data()),rgba.size())),
                "Short RGBA image: "+path);
        bool transparent=false,painted=false;
        for(size_t i=3;i<rgba.size();i+=4) {
            transparent |= rgba[i]==0;
            painted |= rgba[i]>0;
        }
        require(transparent && painted,"Expected artwork with a transparent wood border");
    }
};
} // namespace nesting
