BEGIN { n=480; minS=2; minP=999; print "frame,SSIM,SSIM_Y,PSNR_dB,MSE" }
/^n:/ {
    split($1,indexField,":"); i=indexField[2]+0
    if(i<1 || i>n) bad=1
    for(j=2;j<=NF;j++){
        split($j,v,":")
        if(v[1]=="All"){ s[i]=v[2]; ns++ }
        if(v[1]=="Y"){ y[i]=v[2]; ny++ }
        if(v[1]=="mse_avg"){ mse[i]=v[2]; nm++ }
        if(v[1]=="psnr_avg"){ p[i]=v[2]; np++ }
    }
}
END {
    if(bad || ns!=n || np!=n || ny!=n || nm!=n) exit 2
    for(i=1;i<=n;i++){
        if(s[i]!~/^[0-9]+([.][0-9]+)?$/ || y[i]!~/^[0-9]+([.][0-9]+)?$/ ||
           s[i]+0>1 || y[i]+0>1 || mse[i]!~/^[0-9]+([.][0-9]+)?$/ ||
           (p[i]!="inf" && p[i]!~/^[0-9]+([.][0-9]+)?$/)) exit 2
        f=i-1
        printf "%d,%s,%s,%s,%s\n",f,s[i],y[i],p[i],mse[i]
        sumS+=s[i]; sumM+=mse[i]
        if(s[i]+0<minS){minS=s[i]+0; worstS=f}
        value=p[i]=="inf"?999:p[i]+0
        if(value<minP){minP=value; worstP=f}
    }
    mean=sumS/n
    db=sumM>0?10*log(65025*n/sumM)/log(10):999
    printf "bytes=%.0f MiB=%.3f mean_SSIM=%.6f min_SSIM=%.6f min_SSIM_frame=%d aggregate_PSNR_dB=%.3f min_PSNR_dB=%.2f min_PSNR_frame=%d\n",bytes,bytes/1048576,mean,minS,worstS,db,minP,worstP
    ok=mean>=.995 && minS>=.985 && db>=40 && minP>=37
    print (ok?"PASS numeric screen. Visual review pending.":"FAIL numeric screen. Retain as diagnostic only.")
    if(!ok)exit 3
}
