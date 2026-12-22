// Independent double-precision check of limited-range BT.709 conversion.
// Reads the three RGB checkpoints and the corresponding actual NV12 bytes.
// This test never produces render or video output.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <fstream>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
constexpr int width=3840,height=2160,pixels=width*height,frameBytes=pixels*3/2;
using Bytes=std::vector<unsigned char>;
std::ifstream input(std::string path,std::streamoff size){
    std::ifstream file(path,std::ios::binary|std::ios::ate);
    if(!file || file.tellg()!=size)throw std::runtime_error("Invalid length "+path);
    file.seekg(0);return file;
}
void readFrame(std::ifstream& in,Bytes& data){
    if(!in.read(reinterpret_cast<char*>(data.data()),data.size()))
        throw std::runtime_error("Frame read failed");
}
void test(const Bytes& rgb,const Bytes& yuv,int frame){
    std::array<int,3> worst{},errors{};
    auto check=[&](int component,int pos,double code){
        int actual=yuv[pos];
        if(actual<16 || actual>(component?240:235))throw std::runtime_error("Illegal video range");
        int error=std::abs(actual-int(std::round(code)));
        worst[component]=std::max(worst[component],error);
        errors[component]+=error!=0;
    };
    for(int y=0;y<height;y+=2)for(int x=0;x<width;x+=2){
        double cb=0,cr=0;
        for(int dy:{0,1})for(int dx:{0,1}){
            int p=(y+dy)*width+x+dx;
            double r=rgb[3*p]/255.,g=rgb[3*p+1]/255.,b=rgb[3*p+2]/255.;
            double luma=.2126*r+.7152*g+.0722*b;
            check(0,p,16.+219.*luma);
            cb+=(b-luma)/(2.*.9278);
            cr+=(r-luma)/(2.*.7874);
        }
        int base=pixels+(y/2)*width+x;
        check(1,base,128.+56.*cb);check(2,base+1,128.+56.*cr);
    }
    printf("frame=%d max_Y_Cb_Cr=%d,%d,%d differing_codes=%d,%d,%d\n",
        frame,worst[0],worst[1],worst[2],errors[0],errors[1],errors[2]);
    // Allow fixed-point rounding at a few near-half-code boundaries only.
    for(int j=0;j<3;++j)if(worst[j]>1 || errors[j]>(j?pixels/4:pixels)/100)
        throw std::runtime_error("NV12 conversion exceeds tolerance");
}
}
int main(int argc,char** argv)try{
    if(argc!=2)throw std::runtime_error("Expected out/NN");
    std::string dir=argv[1];
    if(dir.size()!=6 || dir.rfind("out/",0)!=0 || dir.find_first_not_of("0123456789",4)!=dir.npos)
        throw std::runtime_error("Invalid directory");
    auto rgb=input(dir+"/film.rgb",pixels*9);
    auto video=input(dir+"/film.nv12",std::streamoff(frameBytes)*240);
    Bytes image(pixels*3),nv12(frameBytes);
    for(int frame:{0,168,239}){
        video.seekg(std::streamoff(frame)*frameBytes);
        readFrame(rgb,image);readFrame(video,nv12);test(image,nv12,frame);
    }
    puts("PASS BT.709 limited NV12 vs independent reference at 0, 168, 239");
    return 0;
}catch(const std::exception& e){fprintf(stderr,"Video check failed: %s\n",e.what());return 1;}
