#!/bin/bash
# Exercise the same transcript and score checks used after hardware export.
set -euo pipefail
cd "$(dirname "$0")/.."
timeline() {
    awk -v mode="$1" -v fault="$2" 'BEGIN{
        d=mode=="decode"
        print "#media_type 0: video\n#media_type 1: audio\n#tb 0: 1/24\n#tb 1: 1/48000"
        print "#dimensions 0: 3840x2160\n#sample_rate 1: 48000\n#channel_layout_name 1: stereo"
        print "#codec_id 0: " (d?"rawvideo":"h264")
        print "#codec_id 1: " (d?"pcm_s16le":"alac")
        for(i=0;i<480;i++){
            printf "0,%d,%d,1,%d,%d\n",i,i-(fault=="pts" && i==200),d?12441600:900,i
            printf "1,%d,%d,%d,%d,%d\n",2000*i,2000*i,2000-(fault=="sound" && i==479),d?8000:500,i
        }
    }' | awk -v mode="$1" -v codec=h264 -f scripts/timeline.awk >/dev/null
}
quality() {
    awk -v fault="$1" 'BEGIN{
        for(i=1;i<=480-(fault=="short");i++){
            s=fault=="mean"?.994:((fault=="min" && i==150)?.970:.997)
            if(fault=="malformed" && i==33) s="1..5"
            print "n:" i,"Y:0.997 All:" s
            print "n:" i,"mse_avg:" (fault=="mse"?10:0.25),"psnr_avg:" ((fault=="psnr" && i==1)?35:54)
        }
    }' | awk -f scripts/quality.awk >/dev/null
}
for mode in packets decode; do
    timeline "$mode" ok
    for fault in pts sound; do
        if timeline "$mode" "$fault"; then echo "Missed $mode $fault" >&2; exit 1; fi
    done
done
quality ok
for fault in short mean min mse psnr malformed; do
    if quality "$fault"; then echo "Missed $fault" >&2; exit 1; fi
done
echo 'PASS synthetic packet, decode and quality checks, 3 positive and 10 negative cases.'
