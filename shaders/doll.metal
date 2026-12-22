// v6 natural finish. The host concatenates the shared camera, math and
// lighting definitions ahead of this file before compiling the Metal library.
inline void dollBranch(thread float2& knot, float3 p, float dx, float dz,
                       float h, float tilt, float a, float b, float depth) {
    if (abs(p.y-h)>4.f*b+.035f || p.x*dx+p.z*dz<.11f) return;
    float u=(p.x*dz-p.z*dx)/a;
    float v=(p.y-h+.12f*(p.x*dx+p.z*dz-.27f))/b;
    float across=u+tilt*v+.115f*sin(2.4f*v+.51f);
    float d2=across*across+v*v;
    if (d2>20.f) return;
    float r=sqrt(d2+.003f);
    float fall=exp(-.38f*d2);
    knot.x+=a*fall*(across+.11f*v);
    knot.y+=depth*(.72f*smooth(.94f,.12f,r)+.31f*smooth(.24f,0.f,abs(r-1.1f))+
                   fall*(.13f*sin(15.f*r)+.12f));
}

// q is relative to the assembled base and divided by the assembled height.
// The two halves of each hollow turning share one volume, including its knots.
inline float3 dollWood(float3 q, int doll, float footprint) {
    float2 knot=float2(0.f);
    if (doll==0) {
        dollBranch(knot,q,-.824f,.567f,.284f,-.30f,.013f,.022f,.59f);
        dollBranch(knot,q,.63f,.777f,.864f,.42f,.005f,.009f,.4f);
        dollBranch(knot,q,.345f,-.939f,.300f,-.5f,.012f,.016f,.48f);
    } else if (doll==1) {
        dollBranch(knot,q,.846f,.533f,.512f,-.17f,.023f,.010f,.58f);
        dollBranch(knot,q,-.671f,.742f,.098f,.52f,.009f,.005f,.38f);
        dollBranch(knot,q,-.42f,-.907f,.245f,.33f,.018f,.009f,.54f);
    } else {
        dollBranch(knot,q,.828f,.561f,.348f,.23f,.017f,.030f,.62f);
        dollBranch(knot,q,-.885f,.466f,.66f,.17f,.007f,.010f,.35f);
    }
    float x=q.x,y=q.y,z=q.z;
    float rear=smooth(.070f,-.168f,z);
    float cut,body;
    if (doll==1) {
        float u=x-.052f+.022f*sin(5.f*y+2.f*z);
        cut=.70f*y+.99f*u*u+.09f*z+.032f*sin(5.f*x+3.f*y)+rear*(.39f*x-.08f*y);
        cut+=.75f*knot.x;
        body=.53f+.21f*sin(25.f*cut+.91f)+.083f*cos(11.f*cut-.2f);
    } else {
        float u=doll==0?x:-x+.07f*(y-.4f);
        float a=u+.225f+.026f*sin(7.f*y);
        float b=z+.206f+.035f*y;
        float frontCut=sqrt(a*a+b*b)+.006f*sin(18.f*y+u*14.f);
        if (doll==2) frontCut+=.021f*sin(9.f*y-5.f*x)+.023f*(y-.5f);
        cut=frontCut+rear*(.57f*(y-.31f)-.24f*x+.54f*x*x)+.85f*knot.x;
        body=.49f+.22f*sin(25.f*cut)+.19f*sin(6.f*u);
        if (doll==2) body+=.055f*sin(12.f*y+9.f*u)-.075f;
    }
    float along=y+.42f*x-.34f*z;
    float d=cut+.0031f*noise(14.f*cut,6.f*along)+.0013f*noise(37.f*cut,15.f*along)
               +.00051f*noise(85.f*cut,48.f*along);
    float g=d+.0039f*sin(52.f*d+5.f*y)+.0019f*cos(92.f*d);
    float annual=(doll==1?75.f:doll==2?69.f:64.f)*g;
    float band=body+.245f*sin(annual)+.062f*noise(49.f*g,3.f*along);
    float3 dark=float3(.665f,.306f,.111f), pale=float3(.965f,.731f,.438f);
    float3 base=dark+(pale-dark)*smooth(-.06f,1.06f,band);
    float fine=smooth(.006f,.00055f,footprint);
    float mid=smooth(.013f,.0012f,footprint);
    float streaks=noise(194.f*d,14.f*along+3.f*x);
    float late=smooth(.72f,.99f,cos(326.f*g+2.2f*noise(37.f*g,3.f*along)));
    float lines=mid*(.048f*streaks-.081f*late+.034f*noise(89.f*d,5.f*along));
    lines+=fine*(.047f*noise(617.f*d,63.f*along)+.036f*noise(910.f*d+8.f*z,203.f*along)
                 -.077f*smooth(.63f,1.f,cos(1418.f*d+4.f*streaks+7.f*y)));
    return base*((.984f+lines)*(1.f-knot.y));
}

// Straight RGBA8, top-down. Decode and premultiply each tap before interpolation.
inline float4 dollPigment(uchar4 texel) {
    float3 c=float3(texel.xyz)*(1.f/255.f);
    float alpha=float(texel.w)/255.f;
    float3 decoded=c*(c*(c*.305306f+.682171f)+.012523f);
    return float4(decoded*alpha,alpha);
}

inline float4 dollPaint(device const uchar4* paint, float3 uv) {
    float x=sat(uv.x)*4095.f, y=(1.f-sat(uv.y))*2047.f;
    int i=int(x), j=int(y), k=min(i+1,4095), l=min(j+1,2047);
    float4 a=dollPigment(paint[j*4096+i]);
    float4 b=dollPigment(paint[j*4096+k]);
    float4 c=dollPigment(paint[l*4096+i]);
    float4 d=dollPigment(paint[l*4096+k]);
    float4 top=a+(b-a)*(x-float(i)), bottom=c+(d-c)*(x-float(i));
    return top+(bottom-top)*(y-float(j));
}

inline float3 shadeDoll(constant Params& s, device const uchar4* paint, float3 p,
                        float3 n, float3 uv, int id, int mat, float footprint) {
    float3 rel=p-s.pos[id].xyz;
    float3 v=unit(s.eye.xyz-p);
    if (dot(n,v)<0.f) n=-n;
    float3 l=unit(keyCenter-p), rim=unit(rimCenter-p);
    float h=id<2?1.f:id<4?.67f:.42f;
    float3 q=rel*(1.f/h);
    float3 color=dollWood(q,id/2,footprint/h);
    // CPU Material order: Portrait, Wood, Endgrain.
    float rough=mat==2?.52f:.44f;
    if (mat==0 && dot(float3(q.x,0.f,q.z),n)>=-.005f) {
        float4 ink=dollPaint(paint,uv);
        color=ink.xyz+color*(1.f-ink.w);
        rough=.44f+(.37f-.44f)*ink.w;
    }
    float2 vis=visibility(s,p,n,l,id);
    float ambient=vis.y, direct=vis.x;
    float radial=dot(n,float3(rel.x,0.f,rel.z))/h;
    bool cavity=radial<-.01f || (n.y>.92f && rel.y/h<.09f);
    if (cavity) {
        float exposure=id%2 ? smooth(.02f,.42f,rel.y/h) : .26f;
        ambient*=.34f+.52f*exposure;
        direct*=.16f+.72f*exposure;
    }
    float ground=smooth(0.f,.15f*h,p.y);
    ambient*=.58f+.42f*ground;
    direct*=.79f+.21f*ground;
    float nl=sat((dot(n,l)+.10f)/1.10f);
    float nr=sat(dot(n,rim));
    float3 low=float3(.264f,.196f,.152f), high=float3(.361f,.394f,.431f);
    float3 bounce=low+(high-low)*(.5f+.5f*n.y);
    float nv=sat(dot(v,n));
    float3 r=n*(2.f*nv)-v;
    float coat=sat((.44f-rough)/.07f);
    float variation=noise(q.x*48.f+q.z*35.f,40.f*q.y-21.f*q.z);
    float tooth=noise(353.f*q.x-214.f*q.z,417.f*q.y+168.f*q.z)*smooth(.007f,.001f,footprint/h);
    float blur=1.28f*sq(rough+.031f*coat+.012f*variation+.008f*tooth);
    float satin=(.91f-.39f*coat)*(1.f+.055f*variation+.073f*tooth);
    if (mat==2) {
        color*=.84f+.029f*tooth;
        satin*=.69f;
    }
    if (cavity) ambient*=.86f+.14f*smooth(.06f,.39f,q.y);
    if (!cavity && id<4) {
        float joint=abs(q.y-.40f);
        float3 delta=s.pos[id].xyz-s.pos[id^1].xyz;
        ambient*=1.f-.19f*smooth(.006f,0.f,joint)*smooth(.012f,0.f,dot(delta,delta));
    }
    float3 diffuse=bounce*ambient+float3(1.01f,.917f,.799f)*(nl*direct)
                   +float3(.55f,.642f,.702f)*(nr*ambient);
    float fresnel=1.f+3.f*sq(sq(1.f-nv));
    float keySpec=panel(r,l,.215f,.44f,blur);
    float rimSpec=panel(r,rim,.125f,.50f,blur);
    float3 reflection=float3(.55f,.511f,.464f)*(keySpec*direct)+float3(.66f,.77f,.88f)*(rimSpec*ambient);
    return color*diffuse+reflection*(fresnel*satin);
}
