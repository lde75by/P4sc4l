// Experimental offline GTA VI 1.0.2.1 adapter for ViceHook 0.38.1.
// The documented hook API is used only after resolving a unique native ID.
#include <windows.h>
#include "alarm_gate.hpp"
#include <algorithm>
#include <atomic>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <vector>
#include <string>
#include <charconv>

namespace {
constexpr uint64_t kAlarm=0x458EBEB961382E0Aull, kPlayer=0x6471F11FF69D8A77ull;
constexpr uint32_t kBuild=1794606036;
struct NativeContext { uint64_t* args; uint64_t* ret; int32_t argc,retc; };
using Handler=void(*)(NativeContext*);
using Callback=void(*)(const char*,const char*,void*);
HMODULE self{}, vh{};
#define API(name, ret, ...) using name##Fn=ret(*)(__VA_ARGS__); name##Fn name{};
API(scriptRegister,void,HMODULE,void(*)())
API(scriptUnregister,void,HMODULE)
API(scriptWait,void,DWORD)
API(getGameVersion,uint32_t)
API(gameState,uint32_t,uint32_t*)
API(getGameImage,void*,size_t*)
API(memRead,BOOL,const void*,void*,size_t)
API(hookInstall,int,HMODULE,void*,void*,void**,const void*,int)
API(nativeInit,void,uint64_t)
API(nativePush64,void,uint64_t)
API(nativeCall,uint64_t*)
API(nativeExists,BOOL,uint64_t)
API(eventSubscribe,int,HMODULE,const char*,Callback,void*)
API(eventEmit,BOOL,const char*,const char*)
API(logLine,void,const char*)
#undef API
#define LOAD(name) (name=reinterpret_cast<name##Fn>(GetProcAddress(vh,#name)))
void log(const char* line){if(logLine)logLine(line);}
bool available=false,incidentAvailable=false;
Handler original{};
std::mutex lock;
p4::Gate gate;
uint64_t playerA{},playerB{};
unsigned idleMs{}, notifyMs{}, windowMs{};
bool acknowledged=false;
uint32_t unmatched=0;bool unmatchedActor=false;
uint32_t observed=0,heldCalls=0;int lastArgc=0;
thread_local bool replaying=false;

// Resolve the native using the documented negative-argc ID block. Algorithm
// adapted from ViceHook v0.38.1 src/core.cpp (MIT; Ethan Aldrich and contributors).
template<class T> T readBytes(const uint8_t* p) { T v;std::memcpy(&v,p,sizeof(v));return v; }
void* resolveAlarm(uint8_t (&expected)[16]) {
    size_t size=0; auto* base=static_cast<uint8_t*>(getGameImage(&size));
    if(!base || size<4096) return nullptr;
    IMAGE_DOS_HEADER dos{};
    if(!memRead(base,&dos,sizeof(dos)) || dos.e_magic!=IMAGE_DOS_SIGNATURE || dos.e_lfanew<0 ||
       size_t(dos.e_lfanew)>size-sizeof(IMAGE_NT_HEADERS64)) return nullptr;
    IMAGE_NT_HEADERS64 nt{};
    if(!memRead(base+dos.e_lfanew,&nt,sizeof(nt))||nt.Signature!=IMAGE_NT_SIGNATURE||
       nt.FileHeader.TimeDateStamp!=kBuild||nt.OptionalHeader.Magic!=IMAGE_NT_OPTIONAL_HDR64_MAGIC||
       nt.FileHeader.NumberOfSections>96) return nullptr;
    const auto sections=static_cast<size_t>(dos.e_lfanew)+4+sizeof(IMAGE_FILE_HEADER)+nt.FileHeader.SizeOfOptionalHeader;
    const auto nsec=nt.FileHeader.NumberOfSections;
    if(sections>size||nsec*sizeof(IMAGE_SECTION_HEADER)>size-sections) return nullptr;
    std::vector<IMAGE_SECTION_HEADER> headers(nsec);
    if(!memRead(base+sections,headers.data(),headers.size()*sizeof(headers[0])))return nullptr;
    uint32_t start=0,len=0;
    for(const auto& h:headers) if(std::memcmp(h.Name,".text",6)==0){start=h.VirtualAddress;len=h.Misc.VirtualSize;break;}
    if(!len||start>size||len>size-start||len>512u*1024u*1024u)return nullptr;
    auto pd=nt.OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_EXCEPTION];
    if(!pd.Size||pd.VirtualAddress>size||pd.Size>size-pd.VirtualAddress||pd.Size>64u*1024u*1024u||
       pd.Size%sizeof(RUNTIME_FUNCTION))return nullptr;
    std::vector<RUNTIME_FUNCTION> funcs(pd.Size/sizeof(RUNTIME_FUNCTION));
    if(!memRead(base+pd.VirtualAddress,funcs.data(),pd.Size))return nullptr;
    std::vector<uint8_t> text(len);
    for(size_t off=0;off<len;off+=32u*1024u*1024u){
        size_t n=std::min<size_t>(len-off,32u*1024u*1024u);
        if(!memRead(base+start+off,text.data()+off,n))return nullptr;
    }
    void* found=nullptr;
    for(const auto& f:funcs){
        if(f.BeginAddress<start||f.EndAddress<=f.BeginAddress||uint64_t(f.EndAddress)>uint64_t(start)+len)continue;
        size_t begin=f.BeginAddress-start, flen=f.EndAddress-f.BeginAddress;
        if(flen<16)continue;
        const auto* p=text.data()+begin;
        for(size_t o=0;o+4<=std::min<size_t>(flen,80);++o){
            if(std::memcmp(p+o,"\x83\x79\x10\x00",4)!=0)continue;
            int64_t dest=-1;
            for(size_t k=o+4;k<o+16&&k+6<=flen;++k){
                if(p[k]==0x78){dest=int64_t(begin+k+2)+readBytes<int8_t>(p+k+1);break;}
                if(p[k]==0x0F&&p[k+1]==0x88){dest=int64_t(begin+k+6)+readBytes<int32_t>(p+k+2);break;}
            }
            if(dest>=0&&uint64_t(dest)+24<=len){
                auto* cold=text.data()+dest;
                for(int k=0;k<14;++k){
                    if((cold[k]==0x48||cold[k]==0x49)&&cold[k+1]>=0xB8&&cold[k+1]<=0xBF){
                        if(readBytes<uint64_t>(cold+k+2)==kAlarm){
                            void* addr=base+f.BeginAddress;
                            if(found&&found!=addr)return nullptr;
                            found=addr;std::memcpy(expected,p,sizeof(expected));
                        }
                        break;
                    }
                }
            }
            break;
        }
    }
    return found;
}

void detour(NativeContext* c) {
    // No calls to the native API, waits, or allocations on game worker threads.
    if(!replaying && c) {
        std::unique_lock<std::mutex> guard(lock,std::try_to_lock);
        if(guard.owns_lock() && (gate.armed||gate.active)){
            ++observed;lastArgc=c->argc;
            if(c->argc==3 && c->args){
                if(gate.hold({c->args[0],c->args[1],c->args[2]},playerA,playerB)){++heldCalls;return;}
                unmatched=static_cast<uint32_t>(c->args[0]);
                unmatchedActor=(playerA||playerB)&&c->args[1]==playerA&&c->args[2]==playerB;
            }
        }
    }
    original(c);
}
void refreshPlayer(){
    nativeInit(kPlayer); auto* r=nativeCall();
    uint64_t a=r?r[0]:0,b=r?r[1]:0;
    std::lock_guard<std::mutex> g(lock);playerA=a;playerB=b;
}
void release(const char* reason) {
    p4::Batch batch;
    {std::lock_guard<std::mutex> g(lock);if(!gate.armed&&!gate.active)return;batch=gate.release();acknowledged=false;idleMs=0;windowMs=0;}
    // Replay through the supported native-call API on the script fiber only.
    // Never replay an entity handle belonging to a now-different protagonist.
    if(batch.count)refreshPlayer();
    for(size_t i=0;i<batch.count;++i){
        auto c=batch.calls[i];
        if(!(playerA||playerB)||c.actorA!=playerA||c.actorB!=playerB){
            log("P4sc4lAlarm: deferred call dropped: player entity changed.");continue;
        }
        replaying=true;nativeInit(kAlarm);nativePush64(c.location);nativePush64(c.actorA);nativePush64(c.actorB);nativeCall();replaying=false;
    }
    char msg[256];std::snprintf(msg,sizeof(msg),"{\"token\":\"%s\",\"reason\":\"%s\"}",batch.token.c_str(),reason);
    eventEmit("p4sc4l:dispatch:v4:finished",msg);
    if(batch.count)log("P4sc4lAlarm: deferred game alarm replay attempted.");
}
bool number(const std::string& s,unsigned& value,int base=10){
    if(s.empty())return false;
    auto r=std::from_chars(s.data(),s.data()+s.size(),value,base);
    return r.ec==std::errc{}&&r.ptr==s.data()+s.size();
}
void control(const char*,const char* json,void*) {
    if(!available||!json)return;
    // Lua sends a compact JSON string of ASCII fields; reject every other format.
    std::string data(json);
    if(data.size()<3||data.size()>512)return;
    if(data.front()=='"'&&data.back()=='"')data=data.substr(1,data.size()-2);
    std::vector<std::string> f;size_t pos=0;
    for(;;){auto next=data.find('|',pos);f.push_back(data.substr(pos,next-pos));if(next==std::string::npos)break;pos=next+1;}
    if(f.size()<2||f[0].empty()||f[0].size()>48||f[0].find_first_not_of("0123456789-")!=std::string::npos)return;
    if(f[1]=="D"){bool same;{std::lock_guard<std::mutex> g(lock);same=gate.token==f[0];}if(same)release("release");return;}
    if(f[1]=="E"){
        std::lock_guard<std::mutex> g(lock);
        if(gate.active&&gate.token==f[0]){acknowledged=true;idleMs=0;}
        return;
    }
    if(f[1]!="A"||f.size()!=3)return;
    unsigned seconds; if(!number(f[2],seconds)||seconds<120||seconds>300)return;
    bool changed;{std::lock_guard<std::mutex> g(lock);changed=gate.token!=f[0]&&(gate.armed||gate.active);}
    if(changed)release("new-session");
    bool first=false,ok=false;
    {std::lock_guard<std::mutex> g(lock);first=!gate.armed&&!gate.active;ok=gate.arm(f[0],seconds);if(ok)idleMs=0;}
    if(ok){
        if(first){refreshPlayer();log("P4sc4lAlarm: robbery gate armed by Lua.");}
        char msg[128];std::snprintf(msg,sizeof(msg),"{\"token\":\"%s\"}",f[0].c_str());
        eventEmit("p4sc4l:dispatch:v4:armed",msg);
    }
}
void hello(const char*,const char*,void*){
    eventEmit("p4sc4l:dispatch:v4:ready",available?"true":"false");
    eventEmit("p4sc4l:dispatch:v4:incident-ready",incidentAvailable?"true":"false");
}
void reset(const char*,const char*,void*){if(available)release("session-change");}

void scriptMain(){
    if(!LOAD(scriptWait)||!LOAD(getGameVersion)||!LOAD(getGameImage)||!LOAD(memRead)||!LOAD(hookInstall)||
       !LOAD(nativeInit)||!LOAD(nativePush64)||!LOAD(nativeCall)||!LOAD(nativeExists)||!LOAD(eventSubscribe)||
       !LOAD(eventEmit)||!LOAD(logLine))return;
    LOAD(gameState); // optional documented pause/loading state
    incidentAvailable=getGameVersion()==kBuild&&nativeExists(kPlayer)&&nativeExists(0xF6740262543ACD06ull)&&
        nativeExists(0xC6083B9EAAA46238ull)&&nativeExists(0x6FD10A05F266475Dull)&&nativeExists(0x37C62CA51CFFFBFFull);
    log(incidentAvailable?"P4sc4lAlarm: incident dispatch natives present (behavior unverified).":"P4sc4lAlarm: incident dispatch natives unavailable.");
    if(getGameVersion()==kBuild&&nativeExists(kAlarm)&&nativeExists(kPlayer)){
        try {
            uint8_t expected[16]{};void* target=resolveAlarm(expected);
            if(target)
                available=hookInstall(self,target,reinterpret_cast<void*>(detour),reinterpret_cast<void**>(&original),expected,sizeof(expected))>0;
        }catch(...){available=false;}
    }
    log(available?"P4sc4lAlarm: experimental citywide robbery alarm detour installed; general dispatch unverified.":"P4sc4lAlarm: unsupported/conflicting native hook; standard alarms unchanged.");
    const int sub=eventSubscribe(self,"p4sc4l:dispatch:v4:control",control,nullptr);
    const int hi=eventSubscribe(self,"p4sc4l:dispatch:v4:hello",hello,nullptr);
    log(sub>0&&hi>0?"P4sc4lAlarm: v4 event subscriptions ready.":"P4sc4lAlarm: event subscription failed.");
    if(sub<=0||hi<=0){available=false;incidentAvailable=false;}
    eventSubscribe(self,"mods_reloading",reset,nullptr);
    eventSubscribe(self,"player_died",reset,nullptr);
    eventSubscribe(self,"player_spawned",reset,nullptr);
    hello(nullptr,nullptr,nullptr);
    ULONGLONG last=GetTickCount64();unsigned playerMs=0;uint32_t lastUnmatched=0;bool lastActor=false;uint32_t lastObserved=0,lastHeld=0;
    for(;;){
        const auto now=GetTickCount64();unsigned dt=static_cast<unsigned>(std::min<ULONGLONG>(now-last,100));last=now;
        if(available){
            bool engaged;{std::lock_guard<std::mutex> g(lock);engaged=gate.armed||gate.active;}
            if(engaged){
                playerMs+=dt;
                if(playerMs>=250){refreshPlayer();playerMs=0;}
                bool expired=false;char msg[160]{},pass[160]{},stats[160]{};
                const uint32_t blocked=1u|2u|4u|8u|16u|32u|64u|128u|256u|2048u|0x80000000u;
                const bool playing=!gameState||!(gameState(nullptr)&blocked);
                {std::lock_guard<std::mutex> g(lock);
                    if(unmatched&&(unmatched!=lastUnmatched||unmatchedActor!=lastActor)){
                        std::snprintf(pass,sizeof(pass),"P4sc4lAlarm: passed normal alarm at %08X; player actor match=%s.",unmatched,unmatchedActor?"yes":"no");
                        lastUnmatched=unmatched;lastActor=unmatchedActor;
                    }
                    if(observed!=lastObserved||heldCalls!=lastHeld){
                        std::snprintf(stats,sizeof(stats),"P4sc4lAlarm: alarm calls observed=%u held=%u last argc=%d.",observed,heldCalls,lastArgc);
                        lastObserved=observed;lastHeld=heldCalls;
                    }
                    if(playing)idleMs+=dt;notifyMs+=dt;
                    if(gate.active){if(playing)windowMs+=dt;}else windowMs=0;
                    expired=idleMs>5000||(gate.active&&(!acknowledged&&windowMs>5000))||
                        (gate.active&&windowMs>=gate.duration*1000u);
                    if(gate.active&&!acknowledged&&(notifyMs>=500||notifyMs==dt)){
                        std::snprintf(msg,sizeof(msg),"{\"token\":\"%s\",\"kind\":\"robbery-report\",\"hash\":\"%08X\"}",gate.token.c_str(),gate.first);
                        notifyMs=0;
                    }
                }
                if(pass[0])log(pass);
                if(stats[0])log(stats);
                if(expired)release("window-expired-or-heartbeat-lost");
                else if(msg[0]){log("P4sc4lAlarm: queued robbery event; notifying Lua.");eventEmit("p4sc4l:dispatch:v4:started",msg);}
            }else{playerMs=250;notifyMs=0;}
        }
        scriptWait(0);
    }
}
}
BOOL APIENTRY DllMain(HMODULE module,DWORD reason,LPVOID){
    if(reason==DLL_PROCESS_ATTACH){
        self=module;DisableThreadLibraryCalls(module);vh=GetModuleHandleW(L"ViceHook.dll");
        if(vh&&LOAD(scriptRegister)&&LOAD(scriptUnregister))scriptRegister(module,scriptMain);
    }else if(reason==DLL_PROCESS_DETACH&&scriptUnregister)scriptUnregister(module);
    return TRUE;
}
