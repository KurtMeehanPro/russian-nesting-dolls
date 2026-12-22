// RGB24 after v6 transfer -> limited-range BT.709 NV12. One lane owns
// four luma values and their centered CbCr sample. Q16 coefficients and
// positive offsets keep all intermediates inside signed 32-bit range.
kernel void packVideo(constant uint4& size [[buffer(0)]],
                      device const uchar* rgb [[buffer(1)]],
                      device uchar* video [[buffer(2)]],
                      uint i [[thread_position_in_grid]]) {
    uint w=size.x, h=size.y;
    if(i>=w*h/4u)return;
    uint base=(i/(w/2u))*2u*w+(i%(w/2u))*2u;
    int sr=0,sg=0,sb=0;
    for(uint k=0;k<4;k++){
        uint p=base+(k&1u)+(k>>1u)*w;
        int r=rgb[3*p],g=rgb[3*p+1],b=rgb[3*p+2];
        video[p]=uchar(16+((11966*r+40254*g+4064*b+32768)>>16));
        sr+=r;sg+=g;sb+=b;
    }
    int offset=(128<<18)+(1<<17);
    video[w*h+2*i]  =uchar((offset-6596*sr-22188*sg+28784*sb)>>18);
    video[w*h+2*i+1]=uchar((offset+28784*sr-26145*sg-2639*sb)>>18);
}
