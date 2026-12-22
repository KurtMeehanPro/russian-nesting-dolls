// V6 chair pass. Chair mesh positions and the per-chair uv.z offsets
// arrive pre-baked from chairs.hpp. No-hit rays see the wall and floor.
constant float chair_wall_z = -9.65f;
constant float chair_floor_y = -2.18f;
constant float chair_table_left = -1.66f;
constant float chair_table_right = 3.10f;
constant float chair_table_back = -2.14f;
constant float chair_table_front = .445f;

inline float3 shadeChair(float3 p,float3 n,float3 uv,float3 eye) {
    float3 l=unit(keyCenter-p), view=unit(eye-p);
    if(dot(n,view)<0.f) n=-n;
    float3 r=n*(2.f*dot(n,view))-view;
    float s=uv.y, t=uv.x+.006f*noise(uv.z,s*4.f)+.0025f*noise(s*11.f,uv.z+uv.x*19.f);
    float cut=.88f+.10f*noise(17.f*t,uv.z+s)+.11f*noise(t*112.f,s*5.f+uv.z)
              +.071f*noise(t*223.f,s*51.f)+.10f*noise(uv.z,1.f);
    float gloss=panel(r,l,.17f,.26f,.197f+.032f*noise(32.f*t,4.f*s));
    float shade=(.40f+.56f*sat(dot(n,l))+.14f*sat(dot(n,unit(rimCenter-p))))
                *(.56f+.44f*smooth(-1.04f,.5f,p.y));
    float edge=panel(r,unit(float3(-.5f,4.95f,-1.64f)-p),.47f,.28f,.23f);
    float finish=.36f*gloss+.195f*edge+.037f*pow(sat(1.f-dot(n,view)),4.f);
    float rail=smooth(.465f,.51f,p.y);
    shade*=(.61f+.39f*rail)*(.86f+.14f*sat(dot(n,view)));
    return float3(.246f,.066f,.030f)*(cut*shade)+float3(1.f,.86f,.72f)*finish+float3(.008f,.008f,.007f);
}

inline float3 chair_hardwood(float3 p,float pixelSize) {
    float x=p.x/.205f;
    int plank=int(floor(x));
    float z=p.z/2.36f+random2(plank,41);
    int course=int(floor(z));
    float u=x-floor(x), v=z-floor(z);
    float tint=random2(plank,course);
    float flow=u+.08f*noise(p.z*1.9f,float(plank)*1.25f)+.014f*noise(p.z*4.f,u*3.f);
    float fiber=noise(flow*38.f,p.z*7.f);
    float streak=sin(50.f*flow+2.f*sin(flow*8.f+p.z*2.3f));
    float m=.83f+.32f*tint+.057f*noise(flow*7.f,p.z*3.2f)+.035f*fiber+.025f*streak;
    float seam=min(.205f*min(u,1.f-u),2.36f*min(v,1.f-v));
    m*=1.f-.34f*smooth(pixelSize+.0025f,0.f,seam)*sat(.0045f/pixelSize);
    float edge=max(0.f,max(max(chair_table_left-p.x,p.x-chair_table_right),
                            max(chair_table_back-p.z,p.z-chair_table_front)));
    float ambient=.38f+.62f*smooth(0.f,2.8f,edge);
    ambient*=.83f+.15f*exp(-sq((p.x-1.62f)*.35f))+.045f*noise(p.x*.6f,p.z*.44f);
    ambient*=.64f+.36f*smooth(0.f,.78f,p.z-chair_wall_z);
    return float3(.72f,.355f,.126f)*m*ambient*float3(1.f,.91f+.12f*tint,.91f+.17f*tint);
}

inline float3 distantRoom(float3 eye,float3 ray,float invF) {
    float dist=(chair_wall_z-eye.z)/ray.z;
    float3 p=eye+ray*dist, c;
    if(p.y<chair_floor_y) {
        float t=(chair_floor_y-eye.y)/ray.y;
        c=chair_hardwood(eye+ray*t,t*invF/max(.17f,-ray.y));
    } else {
        float h=p.y-chair_floor_y;
        float wash=.81f+.24f*exp(-.031f*sq(p.x-1.55f)-.051f*sq(p.y-1.8f))
                   -.11f*smooth(.56f,0.f,h);
        if(h<.25f) wash*=1.105f-.19f*smooth(.012f,0.f,abs(h-.233f))
                             +.13f*smooth(.015f,0.f,abs(h-.205f))-.25f*smooth(.035f,0.f,h);
        c=float3(.574f,.516f,.444f)*wash*(.89f+.11f*smooth(0.f,2.f,h));
    }
    // Nearest chair in XZ, matching v6's three placed back and side chairs.
    if(ray.y<-.05f) {
        float3 q=eye+ray*((chair_floor_y-eye.y)/ray.y);
        if(q.z>chair_wall_z) {
            float d=min(99.f,sq(q.x-(chair_table_left-.18f))+sq(q.z+1.12f));
            d=min(d,sq(q.x-.30f)+sq(q.z-(chair_table_back-.29f)));
            d=min(d,sq(q.x-(chair_table_right+.19f))+sq(q.z+1.04f));
            c*=(1.f-.40f*exp(-.84f*d))*(.905f+.07f*noise(q.x*.93f,q.z*.76f)
                                         +.043f*noise(q.x*5.f,q.z*1.35f));
        }
    }
    return c;
}
