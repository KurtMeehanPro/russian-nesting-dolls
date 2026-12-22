#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "inputs.hpp"
#include <chrono>
#include <cstdio>
#include <memory>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>

using namespace film;
using Clock=std::chrono::steady_clock;
using Buffer=id<MTLBuffer>;
using CB=id<MTLCommandBuffer>;
using Pipeline=id<MTLComputePipelineState>;
double ms(Clock::time_point t){return std::chrono::duration<double,std::milli>(Clock::now()-t).count();}
#ifndef SCENE_TEST
static std::string reason(NSError *error){return error?error.localizedDescription.UTF8String:"no diagnostic";}
static NSString* source(){
    NSMutableString* code=[NSMutableString string];
    for(NSString* name in @[@"common.metal",@"doll.metal",@"room.metal",@"chairs.metal",@"pixels.metal",@"nv12.metal"]){
        NSError *e=nil;
        NSString* part=[NSString stringWithContentsOfFile:[@"shaders" stringByAppendingPathComponent:name] encoding:NSUTF8StringEncoding error:&e];
        require(part!=nil,"Shader source: "+reason(e));
        [code appendFormat:@"\n#line 1 \"%@\"\n%@\n",name,part];
    }
    return code;
}
#endif

static id<MTLComputeCommandEncoder> checkedCompute(id<MTLComputeCommandEncoder> value){
    require(value!=nil,"Metal compute encoder creation failed");
    return value;
}
static id<MTLBlitCommandEncoder> checkedBlit(id<MTLBlitCommandEncoder> value){
    require(value!=nil,"Metal blit encoder creation failed");
    return value;
}
#ifdef SCENE_TEST
#include "host-tests.hpp"
#else
struct Engine {
    id<MTLDevice> dev;
    id<MTLCommandQueue> queue;
    Pipeline project,cover,auxiliary,blur,mixFocus,beauty,videoPack;
    Buffer dolls,furniture,paint,wood,news,depth,win,projected,mirror,chairs,temp,farImage,output,video=nil;
    Engine(id<MTLDevice> device):dev(device){
        queue=[dev newCommandQueue];require(queue!=nil,"No queue");
        auto t=Clock::now();
        MTLCompileOptions* opt=[MTLCompileOptions new];
        require(opt!=nil,"No Metal compile options");
        opt.mathMode=MTLMathModeSafe;
        opt.mathFloatingPointFunctions=MTLMathFloatingPointFunctionsPrecise;
        NSError* e=nil;
        id<MTLLibrary> lib=[dev newLibraryWithSource:source() options:opt error:&e];
        require(lib!=nil,"MSL compilation: "+reason(e));
        auto make=[&](NSString* name){
            auto f=[lib newFunctionWithName:name];
            require(f!=nil,"Kernel absent: "+std::string(name.UTF8String));
            NSError* err=nil;
            auto pipe=[dev newComputePipelineStateWithFunction:f error:&err];
            require(pipe!=nil,"Pipeline: "+reason(err));
            printf("kernel=%s simd_width=%lu max_threads=%lu\n",name.UTF8String,(unsigned long)pipe.threadExecutionWidth,
                   (unsigned long)pipe.maxTotalThreadsPerThreadgroup);
            return pipe;
        };
        project=make(@"projectTriangles");cover=make(@"cover");auxiliary=make(@"auxiliary");
        blur=make(@"boxBlur");mixFocus=make(@"focusMix");beauty=make(@"beauty");
        videoPack=make(@"packVideo");
        printf("shader_and_pipeline_ms=%.6f\n",ms(t));
    }
    Buffer allocate(size_t bytes,bool shared=false){
        auto buffer=[dev newBufferWithLength:bytes options:shared?MTLResourceStorageModeShared:MTLResourceStorageModePrivate];
        require(buffer!=nil,"GPU memory allocation failed");return buffer;
    }
    template<class T> Buffer upload(const std::vector<T>& src){
        Buffer b=allocate(src.size()*sizeof(T),true);memcpy(b.contents,src.data(),b.length);return b;
    }
    void resident(const Inputs& a,bool wholeFilm){
        auto t=Clock::now();
        dolls=upload(a.dolls);furniture=upload(a.furniture);paint=upload(a.paint.rgba);
        size_t count=0;
        for(auto& level:a.timber.mip)count+=level.tex.size();
        wood=allocate(count*sizeof(F4),true);size_t offset=0;
        for(auto& level:a.timber.mip){
            size_t bytes=level.tex.size()*sizeof(F4);
            memcpy(static_cast<char*>(wood.contents)+offset,level.tex.data(),bytes);offset+=bytes;
        }
        count=0;for(auto& level:a.gazette.levels)count+=level.pixels.size();
        news=allocate(count*sizeof(F4),true);
        F4* ptr=static_cast<F4*>(news.contents);
        for(auto& level:a.gazette.levels)for(auto v:level.pixels)*ptr++=pack(v);
        depth=allocate(width*height*4*4);win=allocate(depth.length);
        projected=allocate(a.dolls.size()*64);
        mirror=allocate(512*288*16);chairs=allocate(1024*576*16);
        temp=allocate(chairs.length);farImage=allocate(chairs.length);output=allocate(rawBytes,true);
        if(wholeFilm)video=allocate(videoBytes,true);
        printf("resident_ms=%.6f wood_bytes=%lu news_bytes=%lu visibility_bytes=%lu\n",
               ms(t),(unsigned long)wood.length,(unsigned long)news.length,(unsigned long)depth.length*2);
    }
    template<class T> void dispatch(CB cb,Pipeline kernel,const T& data,std::initializer_list<Buffer> args,
                                     size_t threads,const unsigned* value=nullptr){
        auto enc=checkedCompute([cb computeCommandEncoder]);
        [enc setComputePipelineState:kernel];
        [enc setBytes:&data length:sizeof(data) atIndex:0];
        unsigned idx=1;
        for(Buffer b:args){[enc setBuffer:b offset:0 atIndex:idx++];}
        if(value)[enc setBytes:value length:sizeof(*value) atIndex:idx];
        auto group=std::min<NSUInteger>(128,kernel.maxTotalThreadsPerThreadgroup);
        [enc dispatchThreads:MTLSizeMake(threads,1,1) threadsPerThreadgroup:MTLSizeMake(group,1,1)];
        [enc endEncoding];
    }
    void visibilityPass(CB cb,const Params& s,Buffer geometry){
        size_t n=s.extent.x*s.extent.y;
        auto zero=checkedBlit([cb blitCommandEncoder]);
        [zero fillBuffer:depth range:NSMakeRange(0,n*4) value:0];
        [zero fillBuffer:win range:NSMakeRange(0,n*4) value:0];
        [zero endEncoding];
        dispatch(cb,project,s,{geometry,projected},s.extent.z);
        for(unsigned pick=0;pick<2;pick++)
            dispatch(cb,cover,s,{projected,depth,win},s.extent.z*32,&pick);
    }
    void soften(CB cb,Buffer src,Buffer dst,const Params& s,unsigned radius){
        for(unsigned j=0;j<6;j++){
            U4 args{s.extent.x,s.extent.y,radius,(s.extent.w==2?2u:0u)+(j&1u)};
            Buffer prev=j==0?src:(j%2?temp:dst);
            Buffer next=j%2?dst:temp;
            dispatch(cb,blur,args,{prev,next},size_t(args.x)*args.y);
        }
    }
    void render(const Params* p,int pose,int trial){
        auto t=Clock::now();
        CB cb=[queue commandBuffer];
        require(cb!=nil,"No command buffer");
        cb.label=[NSString stringWithFormat:@"V6 UHD %d trial %d",pose,trial];
        for(unsigned pass:{1u,2u,0u}){
            const Params& s=p[pass];
            Buffer geometry=(pass==2)?furniture:dolls;
            visibilityPass(cb,s,geometry);
            if(pass==0) {
                dispatch(cb,beauty,s,{geometry,projected,depth,win,paint,wood,news,mirror,chairs,output},width*height);
            }else{
                Buffer target=(pass==1)?mirror:chairs;
                size_t n=s.extent.x*s.extent.y;
                dispatch(cb,auxiliary,s,{geometry,projected,depth,win,paint,target},n);
                soften(cb,target,target,s,pass==1?5:1);
                if(pass==2 && s.center.w>0){
                    soften(cb,target,farImage,s,3);
                    dispatch(cb,mixFocus,s,{target,farImage},n);
                }
            }
        }
        if(video!=nil)dispatch(cb,videoPack,U4{width,height,0,0},{output,video},width*height/4);
        [cb commit];[cb waitUntilCompleted];
        double wall=ms(t);
        require(cb.status==MTLCommandBufferStatusCompleted,"Metal command: "+reason(cb.error));
        double gpu=(cb.GPUEndTime-cb.GPUStartTime)*1000.;
        require(std::isfinite(gpu) && cb.GPUStartTime>0 && gpu>0.,"No positive GPU timestamp interval");
        printf("trial=%d frame=%d status=completed start=%.9f end=%.9f gpu_ms=%.6f wall_ms=%.6f\n",
            trial,pose,cb.GPUStartTime,cb.GPUEndTime,gpu,wall);

    }
};

// All data products are local, single-level fresh output files. A failed
// process cannot produce a successful log, even if a partial file remains.
class LocalOutput {
    FILE* file=nullptr;
    size_t total=0;
public:
    LocalOutput(int dir,const char* name) {
        int fd=openat(dir,name,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);
        require(fd>=0,std::string("Cannot exclusively create ")+name);
        file=fdopen(fd,"wb");
        if(!file){close(fd);throw std::runtime_error("Cannot open output stream");}
    }
    LocalOutput(const LocalOutput&)=delete;
    ~LocalOutput(){if(file)fclose(file);}
    void append(const void* p,size_t n) {
        require(p && fwrite(p,1,n,file)==n,"Short output write");
        total+=n;
    }
    void finish(size_t bytes) {
        const int status=fclose(file);file=nullptr;
        require(total==bytes && status==0,"Output length or close failed");
    }
};

static void renderCold(Engine& engine,const Timeline& poses,int dir){
    LocalOutput rgb(dir,"frames.rgb");
    for(int k=0;k<3;k++) @autoreleasepool {
        engine.render(poses.at(k).data(),checkpoints[k],0);
        rgb.append(engine.output.contents,rawBytes);
    }
    rgb.finish(3*rawBytes);
}
static void repeats(Engine& engine,const Timeline& poses,int dir){
    int fd=openat(dir,"frames.rgb",O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
    struct stat st{};
    require(fd>=0 && !fstat(fd,&st) && S_ISREG(st.st_mode) && st.st_size==off_t(3*rawBytes),
            "Missing cold GPU triplet");
    std::vector<uint8_t> cold(3*rawBytes);
    FILE* file=fdopen(fd,"rb");
    require(file && fread(cold.data(),1,cold.size(),file)==cold.size() && !fclose(file),"Cold read failed");
    // New process, explicit untimed-for-summary warm-up. Test all 18 outputs
    // against the separate cold render before reporting a successful repeat.
    for(int trial=0;trial<=5;++trial){
        auto start=Clock::now();
        for(int j=0;j<3;++j) @autoreleasepool {
            const int k=(j+trial)%3;
            engine.render(poses.at(k).data(),checkpoints[k],trial);
            require(!memcmp(cold.data()+k*rawBytes,engine.output.contents,rawBytes),
                    "GPU frame differs from cold output");
        }
        printf("batch=%d including_memcmp_ms=%.6f warmup=%d\n",trial,ms(start),trial==0);
    }
}
static void renderFilm(Engine& engine,const Timeline& poses,int dir) {
    require(poses.size()==frameCount && engine.video!=nil,"Missing film data");
    LocalOutput movie(dir,"film.nv12"), samples(dir,"film.rgb");
    auto begin=Clock::now();
    for(int frame=0;frame<frameCount;++frame) @autoreleasepool {
        engine.render(poses.at(frame).data(),frame,0);
        movie.append(engine.video.contents,videoBytes);
        for(int sample:checkpoints)
            if(sample==frame)samples.append(engine.output.contents,rawBytes);
    }
    movie.finish(videoBytes*frameCount);
    samples.finish(3*rawBytes);
    printf("film_render_to_close_ms=%.6f nv12_bytes=%zu\n",ms(begin),videoBytes*frameCount);
}
int main(int argc,char** argv) try { @autoreleasepool {
    setbuf(stdout,nullptr);
    const auto all=Clock::now();
    require(argc==3,"Expected cold|repeat|film out/NN");
    const std::string mode=argv[1], path=argv[2];
    const bool filmMode=mode=="film";
    require(filmMode || mode=="cold" || mode=="repeat","Unknown mode");
    const std::string stem="out/";
    require(path.size()==stem.size()+2 && path.rfind(stem,0)==0 &&
            path!="out/00" && path.find_first_not_of("0123456789",stem.size())==path.npos,"Wrong output directory");
    int root=open("out",O_RDONLY|O_DIRECTORY|O_NOFOLLOW);
    require(root>=0,"Missing output root");
    int dir=openat(root,path.c_str()+stem.size(),O_RDONLY|O_DIRECTORY|O_NOFOLLOW);
    close(root);
    require(dir>=0,"Missing local output directory");
    auto data=std::make_unique<Inputs>(filmMode);
    printf("input_prepare_ms=%.6f input_hashes=7 poses=%zu\n",ms(all),data->uniforms.size());
    auto t=Clock::now();
    auto dev=MTLCreateSystemDefaultDevice();
    if(!dev)dev=MTLCopyAllDevices().firstObject;
    require(dev!=nil,"No Metal device visible. No rendering attempted.");
    printf("mode=%s device=%s unified=%d discovery_ms=%.6f samples=4 size=3840x2160\n",
           mode.c_str(),dev.name.UTF8String,dev.hasUnifiedMemory,ms(t));
    Engine engine(dev);
    engine.resident(*data,filmMode);
    const Timeline poses=std::move(data->uniforms);
    data.reset();
    if(mode=="cold")renderCold(engine,poses,dir);
    else if(mode=="repeat")repeats(engine,poses,dir);
    else renderFilm(engine,poses,dir);
    require(close(dir)==0,"Output directory close failed");
    printf("PASS mode=%s commands=%d main_to_close_ms=%.6f\n",
           mode.c_str(),filmMode?frameCount:(mode=="cold"?3:18),ms(all));
    return 0;
}} catch(const std::exception& e) {
    fprintf(stderr,"Stopped: %s\n",e.what()); return 1;
}
#endif
