#!/bin/bash
# Synthetic parser tests only. Never write simulated GPU timings or receipts.
set -euo pipefail
cd "$(dirname "$0")/.."
fixture() {
    awk -v mode="$1" -v fault="$2" 'BEGIN {
        print "input_prepare_ms=1.00 input_hashes=7 poses=" (mode=="film"?240:3)
        print "mode=" mode " device=synthetic parser fixture unified=1 discovery_ms=0.1 samples=4 size=3840x2160"
        split("projectTriangles cover auxiliary boxBlur focusMix beauty packVideo",k," ")
        for (j=1;j<=7;j++) print "kernel=" k[j] " simd_width=32 max_threads=128"
        pose[0]=0; pose[1]=168; pose[2]=239
        n=mode=="cold"?3:mode=="repeat"?18:240
        for(i=0;i<n;i++){
            r=mode=="repeat"?int(i/3):0
            f=mode=="film"?i:pose[(i+r)%3]
            if(fault=="order" && i==1) f=99
            if(fault=="missing" && i==n-1) continue
            printf "trial=%d frame=%d status=completed start=%d.000000000 end=%d.001000000 gpu_ms=%d.000000 wall_ms=2.000000\n", r,f,i+1,i+1,(fault=="timestamp" && !i)?0:1
        }
        if(mode=="film") print "film_render_to_close_ms=1.00 nv12_bytes=2985984000"
        if(fault!="truncated") print "PASS mode=" mode " commands=" n " main_to_close_ms=1.0"
    }'
}
for mode in cold repeat film; do
    fixture "$mode" ok | /usr/bin/perl scripts/proof.pl "$mode" | grep -q "device=synthetic parser fixture mode=$mode"
    for fault in order missing timestamp truncated; do
        if fixture "$mode" "$fault" | /usr/bin/perl scripts/proof.pl "$mode" >/dev/null 2>&1; then
            echo "Unexpected acceptance of $mode $fault" >&2
            exit 1
        fi
    done
done
echo 'PASS synthetic transcript parser only, 3 valid structures and 12 rejection cases. No device run.'
