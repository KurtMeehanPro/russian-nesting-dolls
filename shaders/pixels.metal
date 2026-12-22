// Geometry is shared across all passes. Each visibility buffer is reused only
// after the previous pass has consumed its winners on the Metal queue.
kernel void auxiliary(constant Params& s [[buffer(0)]],device const Triangle* tris [[buffer(1)]],
                     device const Projected* projected [[buffer(2)]], device const float* zbuf [[buffer(3)]],
                     device const uint* winners [[buffer(4)]], device const uchar4* paint [[buffer(5)]],
                     device float4* result [[buffer(6)]],uint i [[thread_position_in_grid]]) {
    if(i>=s.extent.x*s.extent.y)return;
    uint2 xy=uint2(i%s.extent.x,i/s.extent.x);
    float3 ray=sampleRay(s,xy);
    bool chair=s.extent.w==2;
    if(winners[i]==0){
        result[i]=chair?float4(distantRoom(s.eye.xyz,ray,1.f/s.center.z),1.f):float4(0);
        return;
    }
    SampleHit h=unpackHit(s,tris,projected,~winners[i],xy,ray,zbuf[i]);
    if(chair){
        result[i]=float4(shadeChair(h.p,h.n,h.uv,s.eye.xyz),1);
    }else{
        float3 lit=shadeDoll(s,paint,h.p,h.n,h.uv,h.id,h.mat,h.footprint);
        float coverage=.91f*exp(-3.8f*max(0.f,h.p.y));
        result[i]=float4(lit*coverage,coverage);
    }
}
kernel void boxBlur(constant uint4& args [[buffer(0)]],device const float4* src [[buffer(1)]],
                  device float4* dst [[buffer(2)]],uint i [[thread_position_in_grid]]){
    if(i>=args.x*args.y)return;
    int radius=int(args.z);
    int stride=(args.w&1)?int(args.x):1;
    int limit=(args.w&1)?int(args.y):int(args.x);
    int pos=(args.w&1)?int(i/args.x):int(i%args.x);
    int lo=max(-radius,-pos),hi=min(radius,limit-pos-1);
    float4 sum=0;
    for(int k=lo;k<=hi;++k)sum+=src[int(i)+k*stride];
    dst[i]=sum*(1.f/float((args.w&2)?hi-lo+1:2*radius+1));
}
kernel void focusMix(constant Params& s [[buffer(0)]],device float4* base [[buffer(1)]],
                     device const float4* farLayer [[buffer(2)]],uint i [[thread_position_in_grid]]){
    if(i<s.extent.x*s.extent.y)base[i]=mix(base[i],farLayer[i],s.center.w);
}
inline uchar encodeChannel(float x){
    if(x>.72f)x=.72f+.28f*(1.f-exp(-3.57143f*(x-.72f)));
    float y=x<=.0031308f?12.92f*x:1.055f*pow(x,1.f/2.4f)-.055f;
    return uchar(sat(y)*255.f+.5f);
}
kernel void beauty(constant Params& s [[buffer(0)]],device const Triangle* tris [[buffer(1)]],
                   device const Projected* projected [[buffer(2)]],device const float* zbuf [[buffer(3)]],
                   device const uint* winners [[buffer(4)]],device const uchar4* paint [[buffer(5)]],
                   device const float4* wood [[buffer(6)]],device const float4* news [[buffer(7)]],
                   device const float4* mirror [[buffer(8)]],device const float4* chairs [[buffer(9)]],
                   device uchar* result [[buffer(10)]],uint i [[thread_position_in_grid]]){
    uint w=s.extent.x,h=s.extent.y;
    if(i>=w*h/4)return;
    uint2 origin=uint2(i%(w/2),i/(w/2))*2u;
    float3 color=0;
    for(uint k=0;k<4;k++){
        uint2 xy=origin+uint2(k&1u,k>>1);
        uint j=xy.y*w+xy.x;
        float3 ray=sampleRay(s,xy);
        float iz=zbuf[j];
        if(winners[j]==0 || s.eye.y*iz+ray.y<0.f){
            color+=roomRay(s,wood,news,mirror,chairs,ray,1.f/s.center.z,
                           (float(xy.x)+.5f)/float(w),(float(xy.y)+.5f)/float(h));
        }else{
            SampleHit hit=unpackHit(s,tris,projected,~winners[j],xy,ray,iz);
            color+=shadeDoll(s,paint,hit.p,hit.n,hit.uv,hit.id,hit.mat,hit.footprint);
        }
    }
    color*=.25f;
    result[3*i]=encodeChannel(color.x);
    result[3*i+1]=encodeChannel(color.y);
    result[3*i+2]=encodeChannel(color.z);
}
