// V6 dining room. Four-float texels carry linear RGB plus wear or coverage.
// UVs and model coordinates follow the CPU renderer (including pixel centers).
constant float room_left = -1.66f;
constant float room_right = 3.10f;
constant float room_back = -2.14f;
constant float room_front = .445f;
constant float room_floor = -2.18f;

inline float4 room_lerp(float4 a, float4 b, float t) {
    return a + (b-a)*t;
}

inline float4 room_sample(device const float4* pixels, int w, int h, float u, float v) {
    float x=sat(u)*float(w-1), y=sat(v)*float(h-1);
    int a=min(w-2,int(x)), b=min(h-2,int(y));
    int index=b*w+a;
    float tx=x-float(a), ty=y-float(b);
    return room_lerp(room_lerp(pixels[index],pixels[index+1],tx),
                     room_lerp(pixels[index+w],pixels[index+w+1],tx),ty);
}

// Both chains have nine levels. Varnish ends at 12x6, newsprint at 4x3.
// Walk level extents because the last height in the varnish chain is odd
// before halving. The host concatenates whole levels without row padding.
inline float4 room_mip(device const float4* pixels, int w, int h,
                       float u, float v, float footprint) {
    float lod=min(8.f,log2(max(1.f,footprint)));
    int level=int(lod);
    int offset=0;
    for(int j=0;j<level;++j) {
        offset+=w*h;
        w/=2;
        h/=2;
    }
    float4 base=room_sample(pixels+offset,w,h,u,v);
    if(level==8 || lod==float(level)) return base;
    float4 nextLevel=room_sample(pixels+offset+w*h,w/2,h/2,u,v);
    return room_lerp(base,nextLevel,lod-float(level));
}

inline float room_box(float3 eye,float3 inv,float3 lo,float3 hi) {
    float3 a=(lo-eye)*inv, b=(hi-eye)*inv;
    float3 entry=min(a,b), leave=max(a,b);
    float t=max(max(entry.x,entry.y),entry.z);
    float last=min(min(leave.x,leave.y),leave.z);
    return last>=t && t>0.f ? t : 1.e8f;
}

inline float3 room_beyond(float3 eye,float3 ray,device const float4* chairs,float u,float v) {
    float3 inv=1.f/ray;
    float hit=room_box(eye,inv,float3(room_left,-.089f,room_back),
                             float3(room_right,0.f,room_front));
    if(hit<1.e7f) {
        float3 p=eye+ray*hit;
        float m=.74f+.09f*noise(2.f*p.x,p.y*135.f)+.32f*smooth(-.016f,0.f,p.y);
        return float3(.124f,.031f,.012f)*m;
    }
    hit=room_box(eye,inv,float3(room_left+.14f,-.25f,room_back+.14f),
                         float3(room_right-.14f,-.086f,room_front-.14f));
    if(hit<1.e7f)
        return float3(.066f,.017f,.007f)*(.54f+.46f*smooth(-.09f,-.21f,eye.y+ray.y*hit));
    for(int i=0;i<4;++i) {
        float x=i<2 ? room_left+.19f : room_right-.19f;
        float z=(i&1)==0 ? room_back+.19f : room_front-.19f;
        hit=min(hit,room_box(eye,inv,float3(x-.099f,room_floor,z-.099f),
                                    float3(x+.099f,-.087f,z+.099f)));
    }
    if(hit<1.e7f) {
        float3 p=eye+ray*hit;
        return float3(.095f,.025f,.009f)*(.72f+.20f*noise(48.f*p.x,p.y)+.08f*p.y);
    }
    return room_sample(chairs,1024,576,u,v).xyz;
}

inline float3 room_paper_coords(float3 p) {
    float x=p.x+.966f, z=p.z+1.55f;
    return float3((.990268f*x-.139173f*z)/1.04f+.5f,0.f,
                  (.139173f*x+.990268f*z)/.776f+.5f);
}

inline float room_paper_shadow(float3 p) {
    if(p.x>-.14f || p.z>-.71f) return 0.f;
    float3 q=room_paper_coords(p-float3(.012f,0.f,.003f));
    float r=max(1.04f*(abs(q.x-.5f)-.5f),.776f*(abs(q.z-.5f)-.5f));
    return .59f*smooth(.022f,-.014f,r)+.32f*smooth(.069f,-.006f,r);
}

inline bool room_paper_hit(float3 p,float3 ray,float pixelSize,device const float4* news,
                           thread float3& color) {
    if(p.x>-.22f || p.z>-.83f || p.x<-1.69f) return false;
    float3 a=room_paper_coords(p), q=a;
    float thick=.017f;
    for(int i=0;i<2;++i) {
        float u=sat(q.x), v=sat(q.z);
        thick=.014f+.007f*sin(pi*u)+.004f*cos(pi*v)
              +.0045f*exp(-sq((u-.676f)*45.f))+.006f*sq(1.f-u)*sq(v);
        float3 stepToPaper=ray*(thick/ray.y);
        q=room_paper_coords(p+stepToPaper);
    }
    if(q.x>=0.f && q.x<=1.f && q.z>=0.f && q.z<=1.f) {
        float fold=.95f-.1f*exp(-sq((q.x-.665f)*44.f))+.061f*exp(-sq((q.x-.687f)*48.f));
        float3 ink=room_mip(news,1024,768,q.x,q.z,(pixelSize/.776f)*850.f).xyz;
        color=ink*fold*float3(1.f,.971f,.917f);
        return true;
    }
    float3 inv=float3(1.f/(q.x-a.x+1.e-8f),1.f,1.f/(q.z-a.z+1.e-8f));
    float lip=room_box(a,inv,float3(0.f),float3(1.f));
    float edge=min(min(a.x,1.f-a.x),min(a.z,1.f-a.z));
    if(edge>=0.f || lip<1.f) {
        float z=min(1.f,min(max(-a.x*inv.x,(1.f-a.x)*inv.x),max(-a.z*inv.z,(1.f-a.z)*inv.z)));
        float stack=sat(z);
        float folds=.75f-.16f*cos(stack*6.f*pi);
        color=float3(.54f,.457f,.32f)*(.55f+.45f*stack)*folds;
        return true;
    }
    return false;
}

inline float3 roomRay(constant Params& s,device const float4* wood,device const float4* news,
                      device const float4* mirror,device const float4* chairs,
                      float3 ray,float invF,float u,float v) {
    if(ray.y>-.0001f) return room_sample(chairs,1024,576,u,v).xyz;
    float3 eye=s.eye.xyz;
    float t=-eye.y/ray.y;
    // Preserve the CPU multiply-then-add rounding at the tabletop edges.
    float3 planeDelta=ray*t;
    float3 p=eye+planeDelta;
    if(p.x<room_left || p.x>room_right || p.z<room_back || p.z>room_front)
        return room_beyond(eye,ray,chairs,u,v);
    float pixelSize=t*invF/max(.075f,-ray.y);
    float3 paper;
    if(room_paper_hit(p,ray,pixelSize,news,paper)) return paper;

    float tw=room_right-room_left, td=room_front-room_back;
    float4 timber=room_mip(wood,3072,1664,(p.x-room_left)/tw,(p.z-room_back)/td,
                            pixelSize*.72f*3072.f/tw);
    float depth=min(min(p.x-room_left,room_right-p.x),min(p.z-room_back,room_front-p.z));
    float bevel=smooth(.018f,0.f,depth);
    float3 n=float3(0.f,1.f,0.f);
    if(bevel>0.f) {
        float3 outward=depth==room_front-p.z ? float3(0.f,0.f,1.f) :
                       depth==p.z-room_back ? float3(0.f,0.f,-1.f) :
                       depth==p.x-room_left ? float3(-1.f,0.f,0.f) : float3(1.f,0.f,0.f);
        n=unit(n+outward*(bevel*.88f));
    }
    float3 view=unit(-ray), l=unit(keyCenter-p);
    float nv=sat(dot(n,view));
    float3 reflected=n*(2.f*nv)-view;
    float2 vis=visibility(s,p,n,l,-1);
    float contact=0.f;
    for(int i=0;i<5;++i) {
        float4 foot=s.feet[i];
        float r=max(.003f,foot.w), h=max(0.f,foot.y);
        if(h>r*2.f) continue;
        float d2=sq(p.x-foot.x)+sq(p.z-foot.z);
        if(d2>r*r*16.f) continue;
        float d=max(0.f,sqrt(d2)-r);
        float dark=.62f*exp(-d/(.105f*r+h))+.34f*exp(-d/(.52f*r+h));
        contact=max(contact,dark*exp(-h*3.f/r));
        float offset=max(0.f,sqrt(sq(p.x-foot.x-.22f*r)+sq(p.z-foot.z+.32f*r))-r);
        float soft=.26f*exp(-sq(offset/(.70f*r+.025f)))*exp(-2.f*h/r);
        contact+=soft*(1.f-contact);
    }
    float shade=(1.f-contact)*(1.f-room_paper_shadow(p));
    float falloff=.98f-.16f*sat(.18f*sq(p.x-.38f)+.2f*sq(p.z+.45f));
    float3 diffuse=timber.xyz*((.42f*vis.y+.68f*vis.x*sat(dot(n,l)+.24f))*falloff);
    float rough=.21f+.087f*timber.w;
    float light=panel(reflected,unit(float3(.32f,2.65f,-3.52f)-p),.155f,.118f,rough);
    float rim=panel(reflected,unit(rimCenter-p),.14f,.29f,rough);
    float hot=panel(reflected,unit(float3(.85f,2.44f,-5.1f)-p),.079f,.059f,.102f+.028f*timber.w);
    float3 shine=float3(1.f,.885f,.695f)*(light*.83f+hot*1.35f+rim*.23f)*(1.f-.32f*timber.w);
    float fresnel=.046f+.31f*sq(sq(1.f-nv));
    float4 doll=room_sample(mirror,512,288,u,v);
    float3 roomColor=float3(.324f,.244f,.175f)*(.76f+.24f*nv);
    if(reflected.z<-.1f) {
        float dz=room_back-.99f-p.z;
        float3 b=p+reflected*(dz/reflected.z);
        float dx=abs(b.x-.36f);
        float across=smooth(1.f,.48f,dx);
        float rail=smooth(.30f,.54f,b.y)*smooth(.94f,.71f,b.y);
        float bars=.28f+.17f*cos(8.f*pi*dx+pi);
        float chair=across*(rail+(1.f-rail)*bars*smooth(.55f,.3f,b.y));
        roomColor+=(float3(.12f,.035f,.017f)-roomColor)*(chair*.87f);
    }
    float3 reflection=roomColor*(1.f-doll.w)+doll.xyz;
    float3 c=diffuse*(1.f-fresnel)+reflection*fresnel+shine*(1.f-doll.w);
    return c*shade*(1.f-.22f*bevel)+float3(.13f,.081f,.047f)*smooth(.0025f,0.f,abs(depth-.005f));
}
