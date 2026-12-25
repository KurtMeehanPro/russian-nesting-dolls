#pragma once
#include <cerrno>
#include <cstdio>
#include <fcntl.h>
#include <memory>
#include <stdexcept>
#include <string>
#include <sys/stat.h>
#include <unistd.h>

// Hold the directory open for the entire operation. O_NOFOLLOW protects
// only the final component of each open, so descend one component at a time.
class RunDirectory {
    int fd_=-1;
public:
    explicit RunDirectory(const std::string& path) {
        const std::string prefix="data/out/";
        if(path.size()!=prefix.size()+2 || path.compare(0,prefix.size(),prefix)!=0 ||
           path=="data/out/00" || path.find_first_not_of("0123456789",prefix.size())!=path.npos)
            throw std::runtime_error("Expected data/out/NN (01 through 99)");
        int parent=AT_FDCWD;
        for(const char* part:{"data","out",path.c_str()+prefix.size()}){
            int next=openat(parent,part,O_RDONLY|O_DIRECTORY|O_NOFOLLOW);
            if(parent!=AT_FDCWD)close(parent);
            if(next<0)throw std::runtime_error(std::string("Missing or unsafe directory component: ")+part);
            parent=next;
        }
        fd_=parent;
    }
    RunDirectory(const RunDirectory&)=delete;
    ~RunDirectory(){if(fd_>=0)close(fd_);}
    int fd() const {return fd_;}
    void finish(){
        int status=close(fd_);
        fd_=-1;
        if(status)throw std::runtime_error("Output directory close failed");
    }
    void requireVacant(const char* name) const {
        struct stat st{};
        if(fstatat(fd_,name,&st,AT_SYMLINK_NOFOLLOW)==0 || errno!=ENOENT)
            throw std::runtime_error(std::string("Occupied or unsafe output: ")+name);
    }
    using File=std::unique_ptr<FILE,decltype(&std::fclose)>;
    File input(const char* name,off_t bytes) const {
        int f=openat(fd_,name,O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
        if(f<0)throw std::runtime_error(std::string("Missing or unsafe input: ")+name);
        struct stat st{};
        if(fstat(f,&st) || !S_ISREG(st.st_mode) || st.st_size!=bytes){
            close(f);
            throw std::runtime_error(std::string("Invalid file type or length: ")+name);
        }
        File stream(fdopen(f,"rb"),&std::fclose);
        if(!stream){close(f);throw std::runtime_error("Cannot open input stream");}
        return stream;
    }
};
