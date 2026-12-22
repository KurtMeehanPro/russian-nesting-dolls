#pragma once
#include "scene.hpp"
#include <cstdint>

namespace nesting {
namespace gazette {
// Original ink on paper. Bake it once, with a mip chain so the tiny rows of
// type disappear gradually as the camera pulls away or tilts.
struct Level {
    int w,h;
    std::vector<V> pixels;
    Level(int x,int y):w(x),h(y),pixels(size_t(x)*y) {}
    V& at(int x,int y) {return pixels[y*w+x];}
};

struct Sheet {
    std::vector<Level> levels;
    const V paper{.82f,.76f,.61f},ink{.046f,.046f,.044f},
            blue{.042f,.12f,.24f},red{.54f,.055f,.029f};
    uint32_t seed=319773u;
    float rnd() {
        seed=1664525u*seed+1013904223u;
        return (seed>>8)*(1.f/16777216);
    }
    void rect(int x,int y,int w,int h,V color) {
        auto& page=levels.front();
        for(int j=std::max(y,0);j<std::min(y+h,page.h);++j)
            for(int i=std::max(x,0);i<std::min(x+w,page.w);++i)
                page.at(i,j)=color;
    }
    // Hand-set capitals. The first letter can rise above the small caps.
    void type(int x,int y,int width,int height,const string& s,V color,bool caps=false) {
        static constexpr unsigned char alphabet[][7]={
          {14,17,17,31,17,17,17},{30,17,17,30,17,17,30},{15,16,16,16,16,16,15},
          {30,17,17,17,17,17,30},{31,16,16,30,16,16,31},{31,16,16,30,16,16,16},
          {15,16,16,23,17,17,15},{17,17,17,31,17,17,17},{31,4,4,4,4,4,31},
          {7,2,2,2,18,18,12},{17,18,20,24,20,18,17},{16,16,16,16,16,16,31},
          {17,27,21,21,17,17,17},{17,25,25,21,19,19,17},{14,17,17,17,17,17,14},
          {30,17,17,30,16,16,16},{14,17,17,17,21,18,13},{30,17,17,30,20,18,17},
          {15,16,16,14,1,1,30},{31,4,4,4,4,4,4},{17,17,17,17,17,17,14},
          {17,17,17,17,17,10,4},{17,17,17,21,21,21,10},{17,17,10,4,10,17,17},
          {17,17,10,4,4,4,4},{31,1,2,4,8,16,31}};
        float step=float(width)/s.size();
        for(size_t i=0;i<s.size();++i) {
            if(s[i]<'A'||s[i]>'Z') continue;
            int h=caps && i && s[i-1]!=' '?height*3/4:height;
            int left=x+int(step*i),top=y+height-h;
            for(int row=0;row<7;++row) for(int col=0;col<5;++col) {
                if(!(alphabet[s[i]-'A'][row]&(16>>col))) continue;
                int a=left+int(step*col/6), b=left+int(step*(col+1)/6);
                int yy=top+row*h/7;
                int thick=std::max(1,top+(row+1)*h/7-yy);
                rect(a,yy,std::max(1,b-a),thick,color);
                if(caps && (row==0||row==6))
                    rect(a-thick/2,row?yy+thick/2:yy,b-a+thick,std::max(1,thick/2),color);
            }
        }
    }
    void column(int x,int y,int w,int h) {
        for(int j=y;j<y+h-7;j+=10) {
            int end=x+w-int(rnd()*10);
            if(j>y+h-18) end=x+int(w*.63f);
            for(int i=x+(j==y?12:0);i<end;) {
                int n=8+int(rnd()*24);
                for(int k=i;k<std::min(end,i+n);k+=3) {
                    int cap=rnd()<.3f?2:0;
                    rect(k,j+2-cap,2,4+cap,mix(ink,paper,.08f+.35f*rnd()));
                }
                i+=n+5;
            }
        }
    }
    // A stylized autumn print with a winding river and village steeple.
    void landscape(int x,int y,int w,int h) {
        for(int j=0;j<h;++j) for(int i=0;i<w;++i) {
            float u=float(i)/w,v=float(j)/h;
            float horizon=.34f+.046f*std::sin(10*u)+.052f*std::sin(22*u);
            V c=mix(V{.14f,.32f,.55f},paper,sat(v*2.5f));
            if(v>horizon) c={.146f,.19f,.184f};
            if(v>.41f+.045f*std::sin(17*u)+.025f*rnd()) c={.52f,.20f,.056f};
            if(v>.57f) {
                float a=(v-.57f)/.43f;
                float bank=.53f+.078f*std::sin(8*a);
                c=std::abs(u-bank)<.036f+.29f*a+.012f*rnd()
                    ?V{.18f,.33f,.40f}*(.94f+.23f*std::sin(164*v)):V{.23f,.205f,.064f};
            }
            levels[0].at(x+i,y+j)=c;
        }
        for(int i:{56,160,228,394,470}) {
            int px=x+i,py=y+int(.49f*h)+int(14*rnd());
            rect(px,py,44,28,paper);
            for(int k=0;k<14;++k) rect(px-2+k,py-k-1,48-2*k,1,ink);
            for(int k=4;k<40;k+=10) rect(px+k,py+9,5,9,blue);
            if(i==228) {
                rect(px+14,py-44,16,53,paper);
                rect(px+20,py-40,5,9,ink);
                for(int k=0;k<42;++k) rect(px+13+k/5,py-44-k,18-2*(k/5),1,ink);
            }
        }
        for(int i=0;i<25;++i) {
            int px=x+36+int(rnd()*138)+(i%2?388:0);
            int py=y+int((.38f+.4f*rnd())*h);
            rect(px-2,py,5,57,V{.082f,.047f,.028f});
            V leaf=i%4==0?V{.061f,.11f,.068f}:mix(red,V{.765f,.372f,.054f},rnd());
            for(int n=0;n<170;++n) {
                int dx=int(56*rnd())-28,dy=int(72*rnd())-36;
                if(dx*dx*2+dy*dy>1400) continue;
                rect(px+dx,py+dy,4+int(7*rnd()),4+int(6*rnd()),leaf*(.64f+.45f*rnd()-.005f*dy));
            }
        }
        for(int j=0;j<h;++j) for(int i=0;i<w;++i) {
            V& c=levels[0].at(x+i,y+j);
            c=mix(c,paper,.125f+.085f*rnd()+.033f*float((i+2*j)%3));
        }
    }
    Sheet() {
        levels.reserve(10);
        levels.emplace_back(1024,768);
        rect(0,0,1024,768,paper);
        rect(34,26,956,3,ink);
        type(50,40,277,54,"RIVER",blue,true);
        type(48,98,350,61,"LEDGER",blue,true);
        rect(425,48,220,49,red);
        type(437,60,199,25,"WEEKEND",paper);
        column(427,112,218,48);
        rect(34,174,956,4,ink);
        rect(34,182,956,1,ink);
        landscape(35,198,621,285);
        rect(35,492,542,3,mix(ink,paper,.45f));
        type(37,511,618,48,"AUTUMN ON THE RIVER",ink,true);
        for(int i=0;i<3;++i) column(36+i*209,579,196,158);
        rect(674,40,2,697,mix(ink,paper,.45f));
        type(696,42,210,24,"IN TOWN",blue,true);
        column(696,80,289,82);
        type(696,201,286,37,"HARVEST",ink,true);
        type(696,246,237,26,"MARKET",ink,true);
        for(int i=0;i<2;++i) column(696+i*151,289,139,235);
        rect(696,537,290,3,ink);
        type(696,555,203,24,"LOCAL",blue,true);
        column(696,593,289,145);
        rect(35,741,952,2,ink);
        for(auto& c:levels.front().pixels) c=c*(.982f+.032f*rnd());
        while(levels.back().h>=4) {
            const auto& src=levels.back();
            levels.emplace_back(src.w/2,src.h/2);
            auto& dst=levels.back();
            for(int j=0;j<dst.h;++j) for(int i=0;i<dst.w;++i) {
                auto index=2*j*src.w+2*i;
                const auto& p=src.pixels;
                dst.at(i,j)=(p[index]+p[index+1]+p[index+src.w]+p[index+src.w+1])*.25f;
            }
        }
    }
};
} // namespace gazette

} // namespace nesting
