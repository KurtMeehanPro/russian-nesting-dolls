// This build links Foundation only and never creates a Metal device.
// Digest the data in upload order before a GPU is needed. The newspaper is
// expanded to four floats per pixel, exactly as it is in Engine::resident.
inline std::string sceneDigest(const Inputs& a) {
    CC_SHA256_CTX ctx;
    CC_SHA256_Init(&ctx);
    auto add=[&](const auto& v) {
        const auto size=v.size()*sizeof(v[0]);
        require(size<=UINT32_MAX,"Buffer too large");
        CC_SHA256_Update(&ctx,v.data(),CC_LONG(size));
    };
    add(a.dolls);
    add(a.furniture);
    add(a.paint.rgba);
    for(const auto& level:a.timber.mip) add(level.tex);
    for(const auto& level:a.gazette.levels) {
        std::vector<F4> pixels;
        pixels.reserve(level.pixels.size());
        for(auto p:level.pixels) pixels.push_back(pack(p));
        add(pixels);
    }
    add(a.uniforms);
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(digest,&ctx);
    std::string text;
    const char* hex="0123456789abcdef";
    for(auto b:digest){ text+=hex[b>>4]; text+=hex[b&15]; }
    return text;
}

template<class F> void mustThrow(F f,const char* expected){
    try{ f(); }catch(const std::runtime_error& e){
        require(std::string(e.what()).find(expected)!=std::string::npos,e.what());
        return;
    }
    throw std::runtime_error(std::string("Expected rejection: ")+expected);
}

int main(int argc,char** argv) try { @autoreleasepool {
    if(argc==4 && std::string(argv[1])=="--run-path"){
        RunDirectory dir(argv[3]);
        prepareRun(dir,argv[2]);
        puts("PASS host run path");
        return 0;
    }
    require(argc==1,"Expected no arguments or --run-path cold|repeat|film data/out/NN");
    mustThrow([]{checkedCompute(nil);},"compute encoder creation failed");
    mustThrow([]{checkedBlit(nil);},"blit encoder creation failed");
    mustThrow([]{checkAsset(Asset{assets[0].path,"wrong"});},"SHA-256 mismatch");
    mustThrow([]{std::istringstream csv("2,3"); poses(csv);},"Expected frame");
    mustThrow([]{objIndex("-4",3);},"invalid OBJ index");
    puts("PASS nil encoders, bad digest, malformed CSV and invalid index rejected");
    Inputs all(true);
    require(all.uniforms.size()==frameCount,"Expected full timeline");
    auto hash=sceneDigest(all);
    printf("Packed scene SHA-256 %s\n",hash.c_str());
    require(hash=="7e97660fda1ec81e71b8eaa4c83f150a71499f27c1abd60e721d8d90f45a9201",
            "Packed scene differs from v6");
    Inputs three;
    for(int k=0;k<3;++k)require(!memcmp(three.uniforms.at(k).data(),
        all.uniforms.at(checkpoints[k]).data(),sizeof(Passes)),"Still and film uniforms differ");
    printf("PASS seven inputs, %zu doll and %zu chair triangles, texture levels, "
           "240 poses x 3 passes and three stills\n",all.dolls.size(),all.furniture.size());
    return 0;
}}catch(const std::exception& e){fprintf(stderr,"Host check failed: %s\n",e.what());return 1;}
