# Parse FFmpeg framecrc with original PTS. Validate packet timestamps before
# decoder rounding and then validate decoded sample spans independently.
BEGIN{FS=","; if (mode!="packets" && mode!="decode") exit 2}
/^#media_type /{streams++}
/^#tb 0: / {split(substr($0,8),v,"/"); tick=24*v[1]; den=v[2]+0}
$0=="#dimensions 0: 3840x2160" {dim=1}
$0=="#tb 1: 1/48000" {audioHz=1}
$0=="#sample_rate 1: 48000" {rate=1}
$0=="#channel_layout_name 1: stereo" {stereo=1}
$0==("#codec_id 0: " (mode=="packets"?codec:"rawvideo")){video=1}
$0==("#codec_id 1: " (mode=="packets"?"alac":"pcm_s16le")){audio=1}
/^0,/ {
  if(tick<=0 || den<=0 || $4*tick!=den || $3<0 || $3*tick>=480*den ||
      ($3*tick)%den || pts[$3+0]++ || $5<=0) err++
  if(mode=="decode"){
      if($2*tick!=n*den || $3*tick!=n*den || $5!=12441600)err++
      seen[$6]=1
  }
  n++
}
/^1,/ {
  if($2+0!=s+0 || $3+0!=s+0 || $4<=0 || $5<=0 || (mode=="decode" && $5!=4*$4))err++
  s+=$4; na++
}
END {
   for(k in seen)u++
   printf "%s codec_match=%d ALAC_or_PCM=%d UHD=%d frames=%d video_s=%.6f audio_blocks=%d stereo_sample_frames=%d audio_s=%.6f errors=%d\n",mode,video,audio,dim,n,n/24,na,s,s/48000,err
   if(mode=="decode")printf "Distinct decoded CRCs=%d\n",u
   if(streams!=2 || !video || !audio || !dim || !audioHz || !rate || !stereo ||
       n!=480 || s!=960000 || err || (mode=="decode" && u<150))exit 1
}
