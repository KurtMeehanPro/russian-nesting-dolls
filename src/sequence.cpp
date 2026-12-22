// Only byte copies, hashing, and lossless layout conversion for host QA.
#include <CommonCrypto/CommonDigest.h>
#include <array>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <stdexcept>
#include <string>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

namespace {
using Bytes=std::vector<unsigned char>;
constexpr int count=240;
constexpr size_t y=3840*2160, c=y/4, size=y+c+c;
constexpr auto original="film.nv12";
constexpr auto movie="sequence.nv12";
constexpr auto digest="4950fa88b7fb3354449993efd8069341d836ec585f41f2985291bc84a0b2de3c";
constexpr auto fullDigest="4d0da896adca066cd2a8b835739b549a7ff11e66b95bbe780ba22a9eb2f6981b";
void check(bool pass,const char* message){if(!pass)throw std::runtime_error(message);}
struct Hash {
    CC_SHA256_CTX state{};
    Hash(){CC_SHA256_Init(&state);}
    void add(const Bytes& v){CC_SHA256_Update(&state,v.data(),CC_LONG(v.size()));}
    std::string finish(){
        unsigned char bytes[32];CC_SHA256_Final(bytes,&state);
        std::string text;
        const char* chars="0123456789abcdef";
        for(auto b:bytes){text+=chars[b>>4];text+=chars[b&15];}
        return text;
    }
};
std::string hash(const Bytes& v){Hash h;h.add(v);return h.finish();}
FILE* input(const char* path,int n){
    struct stat info{};
    check(!lstat(path,&info) && S_ISREG(info.st_mode) && info.st_size==off_t(size)*n,"Wrong file type or length");
    FILE* f=fopen(path,"rb");check(f,"Cannot open raw file");return f;
}
void readFrame(FILE* f,Bytes& bytes){
    check(fread(bytes.data(),1,size,f)==size,"Raw frame read failed");
}
void writeFrame(FILE* f,const Bytes& bytes){
    check(fwrite(bytes.data(),1,size,f)==size,"Raw frame write failed");
}

// Output 239 and 240 deliberately share the last pose.
constexpr int sourceIndex(int out){return out<count?out:2*count-1-out;}
using Frames=std::array<std::string,count>;
Frames inspect(FILE* src){
    Frames expected;
    Hash source;
    Bytes f(size);
    for(auto& h:expected){readFrame(src,f);source.add(f);h=hash(f);}
    check(source.finish()==digest,"240-frame NV12 differs from the approved render");
    return expected;
}
void assemble(FILE* src){
    FILE* dst=fopen(movie,"wbx");check(dst,"Exclusive output creation failed");
    Bytes bytes(size);
    check(!fseeko(src,0,SEEK_SET),"Rewind failed");
    for(int i=0;i<count;++i){readFrame(src,bytes);writeFrame(dst,bytes);}
    for(int i=count-1;i>=0;--i){
        check(!fseeko(src,off_t(i)*size,SEEK_SET),"Reverse seek failed");
        readFrame(src,bytes);writeFrame(dst,bytes);
    }
    check(!fclose(dst),"Raw close failed");
}
void verify(const Frames& expected){
    auto dst=input(movie,2*count);
    Bytes f(size);
    Hash full,front,back;
    puts("output_frame,source_frame,time_ticks_24fps,frame_sha256");
    for(int out=0;out<2*count;out++){
        readFrame(dst,f);full.add(f);(out<count?front:back).add(f);
        int index=sourceIndex(out);
        auto got=hash(f);
        check(got==expected[index],"Per-frame SHA-256 failed");
        printf("%d,%d,%d,%s\n",out,index,out,got.c_str());
    }
    check(!fflush(stdout),"Frame report write failed");
    auto prefix=front.finish(), complete=full.finish();
    check(prefix==digest && complete==fullDigest,"Sequence hash changed");
    int stationary=1;
    while(stationary<count && expected[count-1-stationary]==expected.back())++stationary;
    fprintf(stderr,"PASS 480/480 frame hashes, 3840x2160 NV12, 24 fps, 20 s, %zu bytes\n"
        "Forward SHA256 %s\nReverse SHA256 %s\nFull SHA256 %s\n"
        "First and last %s\nTurn 239 and 240 %s\nOriginal terminal identical-frame run %d, preserved across turn %d\n",
        size*2*count,prefix.c_str(),back.finish().c_str(),complete.c_str(),
        expected[0].c_str(),expected.back().c_str(),stationary,2*stationary);
    fclose(dst);
}

// Only deinterleave Cb/Cr. Check every input byte before passing planar data to FFmpeg.
void unpack(const Bytes& raw,Bytes& planes,Bytes& proof){
    const size_t samples=raw.size()/6, luma=4*samples;
    memcpy(planes.data(),raw.data(),luma);
    for(size_t i=0;i<samples;++i){
        planes[luma+i]=raw[luma+i*2];planes[luma+samples+i]=raw[luma+i*2+1];
    }
    memcpy(proof.data(),planes.data(),luma);
    for(size_t j=0;j<2*samples;++j)proof[luma+j]=planes[luma+(j%2)*samples+j/2];
    check(raw==proof,"NV12 layout round trip failed");
}
void planar(){
    auto file=input(movie,2*count);
    Bytes raw(size),planes(size),proof(size);
    Hash full;
    for(int frame=0;frame<2*count;frame++){
        readFrame(file,raw);full.add(raw);
        unpack(raw,planes,proof);
        writeFrame(stdout,planes);
    }
    check(full.finish()==fullDigest,"Raw sequence changed before scoring");
    check(!fflush(stdout),"Flush failed");fclose(file);
    fprintf(stderr,"%d exact NV12 layout round trips\n",2*count);
}

void selfTest(){
    for(int i=0;i<count;i++){
        check(sourceIndex(i)==i && sourceIndex(479-i)==i,"Frame mapping failed");
    }
    Bytes raw{16,17,18,19,20,21,22,23,100,150,101,151};
    Bytes planes(raw.size()),proof(raw.size());
    unpack(raw,planes,proof);
    check(planes==Bytes{16,17,18,19,20,21,22,23,100,101,150,151},"Unexpected plane layout");
    check(hash(Bytes{'a','b','c'})=="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
          "Unexpected SHA-256 result");
    puts("PASS mapping for 480 frames, NV12 round trip and SHA-256");
}
}
int main(int argc,char** argv)try{
    check(argc==2,"Expected assemble, verify, planar or self-test");
    const std::string mode=argv[1];
    if(mode=="assemble" || mode=="verify"){
        auto src=input(original,count);
        auto expected=inspect(src);
        if(mode=="assemble")assemble(src);
        fclose(src);
        verify(expected);
    }else if(mode=="planar")planar();
    else if(mode=="self-test")selfTest();
    else throw std::runtime_error("Unknown mode");
    return 0;
}catch(const std::exception& e){fprintf(stderr,"Stopped: %s\n",e.what());return 1;}
