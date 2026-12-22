#include <metal_stdlib>
using namespace metal;
constant float pi=3.14159265358979323846f;
constant float3 keyCenter=float3(-1.25f,2.38f,1.88f);
constant float3 rimCenter=float3(2.85f,1.89f,-1.46f);
struct Params {
    float4 eye,forward,right,up,center;
    float4 pos[5],feet[5],blocks[8];
    uint4 extent; // sample width, height, triangle count, pass (0 beauty, 1 reflected, 2 chair)
};
struct Point {float4 p,n,uv;};
struct Triangle {Point a,b,c;};
struct Projected {float4 a,b,c; int4 bounds;};
inline float sat(float x){return clamp(x,0.f,1.f);}
inline float sq(float x){return x*x;}
inline float smooth(float a,float b,float x){float t=sat((x-a)/(b-a));return t*t*(3.f-2.f*t);}
inline float3 unit(float3 x){return x/max(length(x),1.e-12f);}
inline float random2(int x,int y){
    uint n=uint(x)*2654435761u+uint(y)*2246822519u;
    n^=n>>16; n*=0x7feb352du; n^=n>>15; n*=0x846ca68bu; n^=n>>16;
    return float(n>>8)*(1.f/16777216);
}
inline float noise(float x,float y){
    int a=int(floor(x)),b=int(floor(y));
    float u=smooth(0,1,x-a),v=smooth(0,1,y-b);
    return 2.f*mix(mix(random2(a,b),random2(a+1,b),u),mix(random2(a,b+1),random2(a+1,b+1),u),v)-1.f;
}
inline float panel(float3 r,float3 light,float halfW,float halfH,float blur) {
    float z=dot(r,light);
    if(z<=0) return 0;
    float3 u=unit(cross(float3(0,1,0),light)),v=cross(light,u);
    float dx=dot(r,u),dy=dot(r,v);
    float w2=sq(halfW)+sq(blur),h2=sq(halfH)+sq(blur);
    float d2=sq(dx)/w2+sq(dy)/h2;
    return z*exp(-.56f*d2-.075f*d2*d2)*(halfW*halfH/sqrt(w2*h2));
}
constant int owners[8]={0,0,1,2,2,3,4,4};
inline float2 visibility(constant Params& s,float3 p,float3 n,float3 l,int id){
    float occ=0,shade=0;
    for(int i=0;i<8;i++){
        if(owners[i]==id)continue;
        float3 v=s.blocks[i].xyz-p;
        float radius=s.blocks[i].w;
        float d2=dot(v,v),r2=radius*radius;
        if(d2>r2*130)continue;
        float along=dot(v,l),facing=dot(v,n);
        if(facing>-radius*.4f)occ=max(occ,sat((facing+.4f*radius)/sqrt(d2+.18f*r2))*sat(r2/(d2+.08f*r2)));
        if(along>0 && facing>-.35f*radius){
            float penumbra=.44f*along+.04f*radius;
            float d=sqrt(max(0.f,d2-along*along));
            float cover=smooth(radius+penumbra,radius-penumbra,d);
            cover*=sat(1.5f*r2/sq(penumbra))*smooth(0,.9f*radius,along)*smooth(-.35f*radius,.2f*radius,facing);
            shade=max(shade,cover);
        }
    }
    return float2(1-.89f*shade,1-.68f*occ);
}
inline float3 sampleRay(constant Params& s,uint2 xy){
    float3 dx=s.right.xyz*((float(xy.x)+.5f-s.center.x)/s.center.z);
    float3 dy=s.up.xyz*((s.center.y-float(xy.y)-.5f)/s.center.z);
    return s.forward.xyz+dx+dy;
}
inline float edgeFn(float2 a,float2 b,float2 p){
    return fma(b.x-a.x,p.y-a.y,-(b.y-a.y)*(p.x-a.x));
}
inline float4 projectPoint(constant Params& s,float3 world){
    float3 d=world-s.eye.xyz;
    float z=dot(d,s.forward.xyz);
    if(z<.0001f)return float4(0);
    return float4(s.center.x+dot(d,s.right.xyz)*s.center.z/z,
                  s.center.y-dot(d,s.up.xyz)*s.center.z/z,1.f/z,0);
}
kernel void projectTriangles(constant Params& s [[buffer(0)]],device const Triangle* tris [[buffer(1)]],
                         device Projected* projected [[buffer(2)]],uint i [[thread_position_in_grid]]){
    if(i>=s.extent.z)return;
    device const Triangle& t=tris[i];
    float3 offset=s.extent.w==2?float3(0):s.pos[uint(t.a.p.w)].xyz;
    Projected a;
    a.a=projectPoint(s,t.a.p.xyz+offset);
    a.b=projectPoint(s,t.b.p.xyz+offset);
    a.c=projectPoint(s,t.c.p.xyz+offset);
    float area=edgeFn(a.a.xy,a.b.xy,a.c.xy);
    float2 lo=max(float2(0),min(a.a.xy,min(a.b.xy,a.c.xy)));
    float2 hi=min(float2(s.extent.xy)-1.f,max(a.a.xy,max(a.b.xy,a.c.xy)));
    a.bounds=int4(0);
    if(a.a.z>0 && a.b.z>0 && a.c.z>0 && abs(area)>=1.e-9f && all(lo<=hi+1.f) &&
       all(lo<float2(s.extent.xy)) && all(hi>=0.f)) {
        a.bounds=int4(int2(lo),int2(hi)+1-int2(lo));
        a.a.w=1.f/area;
    }
    projected[i]=a;
}
inline float3 bary(Projected t,float2 pos){
    float v=edgeFn(t.c.xy,t.a.xy,pos)*t.a.w;
    float k=edgeFn(t.a.xy,t.b.xy,pos)*t.a.w;
    return float3(1.f-v-k,v,k);
}
// Each SIMD group covers one triangle. Resolve positive reciprocal Z, then
// deterministic equal-depth ties in original draw order. No CPU hit array.
kernel void cover(constant Params& s [[buffer(0)]],device const Projected* projected [[buffer(1)]],
                  device atomic_uint* zbuf [[buffer(2)]],device atomic_uint* winners [[buffer(3)]],
                  constant uint& pick [[buffer(4)]],uint index [[thread_position_in_grid]]) {
    uint tri=index>>5;
    if(tri>=s.extent.z)return;
    Projected t=projected[tri];
    uint w=t.bounds.z,h=t.bounds.w;
    for(uint j=index&31u;j<w*h;j+=32u) {
        uint2 xy=uint2(t.bounds.xy)+uint2(j%w,j/w);
        float3 weights=bary(t,float2(xy)+.5f);
        if(any(weights<-.000005f)) continue;
        float iz=weights.x*t.a.z+weights.y*t.b.z+weights.z*t.c.z;
        if(iz<=0)continue;
        uint i=xy.y*s.extent.x+xy.x;
        uint bits=as_type<uint>(iz);
        if(pick==0) atomic_fetch_max_explicit(zbuf+i,bits,memory_order_relaxed);
        else if(atomic_load_explicit(zbuf+i,memory_order_relaxed)==bits)
            atomic_fetch_max_explicit(winners+i,~tri,memory_order_relaxed);
    }
}
struct SampleHit { float3 p,n,uv; int id,mat; float footprint; };
inline SampleHit unpackHit(constant Params& s,device const Triangle* tris,device const Projected* projected,
                           uint tri,uint2 xy,float3 ray,float iz) {
    Projected t=projected[tri];
    float3 weights=bary(t,float2(xy)+.5f);
    float b=weights.y*t.b.z/iz,c=weights.z*t.c.z/iz,a=1.f-b-c;
    device const Triangle& srcTri=tris[tri];
    SampleHit hit;
    hit.p=s.eye.xyz+ray*(1.f/iz);
    hit.n=unit(srcTri.a.n.xyz*a+srcTri.b.n.xyz*b+srcTri.c.n.xyz*c);
    hit.uv=srcTri.a.uv.xyz*a+srcTri.b.uv.xyz*b+srcTri.c.uv.xyz*c;
    hit.id=int(srcTri.a.p.w); hit.mat=int(srcTri.a.n.w);
    hit.footprint=1.f/(iz*s.center.z);
    return hit;
}
