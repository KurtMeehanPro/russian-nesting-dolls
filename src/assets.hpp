#pragma once
#include <CommonCrypto/CommonDigest.h>
#include <array>
#include <fstream>
#include <stdexcept>
#include <string>

namespace film {
// Check the decoded map and mesh inputs even when launched directly.
struct Asset { const char* path; const char* hash; };
inline constexpr Asset assets[]={
    {"assets/frames.csv","ebf893af448c13829c6df236cc76624315ec54c7f3b0f386ad7ab68bddd2a26d"},
    {"build/portrait.pam","150098ff83bf5ca982f99435d505c16360d86a731fb58ff13d6bbbb0a61df58b"},
    {"assets/models/outer_top.obj","f8d5ebb79786627eec7abc4aa542de1eee6058423600ad6ff645ae21882759f9"},
    {"assets/models/outer_bottom.obj","598d145c2a141090495e3080fc1c605eb0b7b6a3c601810bd50920a393ca4d25"},
    {"assets/models/middle_top.obj","449e43df4b69164c478f15a6e8bfbf819bdafefb5c35f16fac7dadf30a11048e"},
    {"assets/models/middle_bottom.obj","ffae999a68c048e8d1c7eec8fbcaf84cc3107cdd7dc6218d2ddd81aee48a01a1"},
    {"assets/models/inner.obj","9ca20685fa6f7df80b8bde8f2df0c52abc09643fe5ce9d691f91d964ad2a02af"},
};
static_assert(sizeof(assets)/sizeof(Asset)==7);
inline std::string sha256(const char* path){
    std::ifstream in(path,std::ios::binary);
    if(!in)throw std::runtime_error(std::string("Missing input ")+path);
    CC_SHA256_CTX ctx;
    CC_SHA256_Init(&ctx);
    std::array<char,65536> chunk;
    while(in.read(chunk.data(),chunk.size()) || in.gcount()>0)
        CC_SHA256_Update(&ctx,chunk.data(),(CC_LONG)in.gcount());
    if(in.bad() || !in.eof())throw std::runtime_error(std::string("Could not read ")+path);
    unsigned char digest[CC_SHA256_DIGEST_LENGTH]; CC_SHA256_Final(digest,&ctx);
    constexpr char hex[]="0123456789abcdef";
    std::string out;
    for(auto b:digest){out.push_back(hex[b>>4]);out.push_back(hex[b&15]);}
    return out;
}
inline void checkAsset(const Asset& entry){
    if(sha256(entry.path)!=entry.hash)
        throw std::runtime_error(std::string("SHA-256 mismatch for ")+entry.path);
}
inline void verifyAssets(){for(auto& entry:assets)checkAsset(entry);}
}
