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
constexpr uint64_t kSite=0x916768C5DC5526ADull,kActive=0xBB37C9E0E033A2A5ull,kExists=0xD1F0E9882BD42914ull;
constexpr uint64_t kSiteState=0x4BE4B4294A8DD724ull,kReaction=0x8540D7475BA32A23ull;
constexpr uint32_t kAlarmRva=0x446A810,kStateRva=0x446A470,kReactionRva=0x446A870;
constexpr uint32_t kBlocked=1u|2u|4u|8u|16u|32u|64u|128u|256u|2048u|0x80000000u;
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
bool available=false,incidentAvailable=false,spawnAvailable=false;
Handler original{},originalState{},originalReaction{},originalCrime{},originalDispatch{},originalElement{};
uint32_t traceCounts[4]{};
std::mutex lock;
p4::Gate gate;
p4::Notices notices;
uint64_t playerA{},playerB{};
uint32_t playerSite{},trackedSite{};
ULONGLONG sampleAt{};
bool siteAvailable=false,alarmStateAvailable=false,entityExistsAvailable=false;
uint32_t stateCount{},reactionCount{},lastStateSite{},lastReactionSite{},lastStateValue{};
unsigned idleMs{}, notifyMs{}, windowMs{};
bool acknowledged=false;
uint32_t unmatched=0;bool unmatchedActor=false;
uint32_t observed=0,heldCalls=0,siteMatchedCalls=0;int lastArgc=0;
thread_local bool replaying=false;

// Resolve the native using the documented negative-argc ID block. Algorithm
// adapted from ViceHook v0.38.1 src/core.cpp (MIT; Ethan Aldrich and contributors).
template<class T> T readBytes(const uint8_t* p) { T v;std::memcpy(&v,p,sizeof(v));return v; }
void* resolveKnown(uint32_t rva,uint64_t id,uint8_t (&expected)[16]) {
    size_t size=0;auto* base=static_cast<uint8_t*>(getGameImage(&size));
    if(!base||size<4096||rva>size||size-rva<80)return nullptr;
    IMAGE_DOS_HEADER dos{};IMAGE_NT_HEADERS64 nt{};
    if(!memRead(base,&dos,sizeof(dos))||dos.e_magic!=IMAGE_DOS_SIGNATURE||dos.e_lfanew<0||
       size_t(dos.e_lfanew)>size-sizeof(nt)||!memRead(base+dos.e_lfanew,&nt,sizeof(nt))||
       nt.Signature!=IMAGE_NT_SIGNATURE||nt.FileHeader.TimeDateStamp!=kBuild)return nullptr;
    uint8_t p[80]{};
    if(!memRead(base+rva,p,sizeof(p)))return nullptr;
    for(size_t o=0;o+4<=sizeof(p);++o){
        if(std::memcmp(p+o,"\x83\x79\x10\x00",4)!=0)continue;
        int64_t dest=-1;
        for(size_t j=o+4;j<o+16&&j+6<=sizeof(p);++j){
            if(p[j]==0x78){dest=int64_t(rva+j+2)+readBytes<int8_t>(p+j+1);break;}
            if(p[j]==0x0F&&p[j+1]==0x88){dest=int64_t(rva+j+6)+readBytes<int32_t>(p+j+2);break;}
        }
        uint8_t cold[24]{};
        if(dest<0||uint64_t(dest)+sizeof(cold)>size||!memRead(base+dest,cold,sizeof(cold)))return nullptr;
        for(size_t j=0;j<14;++j)if((cold[j]==0x48||cold[j]==0x49)&&cold[j+1]>=0xB8&&cold[j+1]<=0xBF){
            if(readBytes<uint64_t>(cold+j+2)==id){std::memcpy(expected,p,sizeof(expected));return base+rva;}
            break;
        }
        return nullptr;
    }
    return nullptr;
}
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
        if(guard.owns_lock()){
            const bool engaged=gate.armed||gate.active;
            if(engaged){++observed;lastArgc=c->argc;}
            if(c->argc==3 && c->args){
                const p4::Call call{c->args[0],c->args[1],c->args[2]};
                const auto now=GetTickCount64();
                const bool fresh=sampleAt && now-sampleAt<=350;
                if(fresh && p4::matches(call,playerA,playerB,playerSite)){
                    const auto site=static_cast<uint32_t>(call.location);
                    const bool held=gate.hold(call,playerA,playerB,playerSite);
                    notices.push(site,held,now);
                    if(held){
                        ++heldCalls;if(call.actorA!=playerA||call.actorB!=playerB)++siteMatchedCalls;
                        trackedSite=site;return;
                    }
                }
                if(engaged){
                    unmatched=static_cast<uint32_t>(call.location);
                    unmatchedActor=(playerA||playerB)&&call.actorA==playerA&&call.actorB==playerB;
                }
            }
        }
    }
    original(c);
}
// Observers never alter native arguments or results; the worker thread only
// captures bounded counters and the latest call. Logging stays on the fiber.
void observe(NativeContext* c,bool reaction){
    std::unique_lock<std::mutex> g(lock,std::try_to_lock);
    if(!g.owns_lock()||(!gate.armed&&!gate.active)||!c||!c->args||c->argc<1)return;
    const auto site=static_cast<uint32_t>(c->args[0]);
    if(reaction){++reactionCount;lastReactionSite=site;}
    else{++stateCount;lastStateSite=site;lastStateValue=c->argc>1?static_cast<uint32_t>(c->args[1]):0;}
}
void detourState(NativeContext* c){observe(c,false);originalState(c);}
void detourReaction(NativeContext* c){observe(c,true);originalReaction(c);}
// Early-path probes are read-only: crime records contain pointers and cannot
// safely be deferred without an established ownership/lifetime contract.
void traceEarly(unsigned kind,NativeContext* c,Handler originalFn){
    {std::unique_lock<std::mutex> g(lock,std::try_to_lock);
     if(g.owns_lock()&&(gate.armed||gate.active)&&c&&c->args&&c->argc>0)++traceCounts[kind];}
    originalFn(c);
}
void detourCrime(NativeContext* c){traceEarly(0,c,originalCrime);}
void detourDispatch(NativeContext* c){traceEarly(2,c,originalDispatch);}
void detourElement(NativeContext* c){traceEarly(3,c,originalElement);}
uint32_t siteOf(uint64_t a,uint64_t b){
    if(!siteAvailable||!(a||b))return 0;
    nativeInit(kSite);nativePush64(a);nativePush64(b);nativePush64(1);
    auto* r=nativeCall();return r?static_cast<uint32_t>(r[0]):0;
}
bool entityExists(uint64_t a,uint64_t b){
    if(!entityExistsAvailable||!(a||b))return false;
    nativeInit(kExists);nativePush64(a);nativePush64(b);auto* r=nativeCall();return r&&r[0]==1;
}
int alarmActive(uint32_t site){
    if(!alarmStateAvailable||!site)return -1;
    nativeInit(kActive);nativePush64(site);auto* r=nativeCall();
    return r&&r[0]<=1?static_cast<int>(r[0]):-1;
}
void refreshPlayer(){
    if(gameState&&(gameState(nullptr)&kBlocked)){
        std::lock_guard<std::mutex> g(lock);playerA=playerB=0;playerSite=0;sampleAt=0;return;
    }
    nativeInit(kPlayer);auto* r=nativeCall();uint64_t a=r?r[0]:0,b=r?r[1]:0;
    const auto site=siteOf(a,b);
    std::lock_guard<std::mutex> g(lock);playerA=a;playerB=b;playerSite=site;sampleAt=GetTickCount64();
}
void release(const char* reason) {
    p4::Batch batch;
    {std::lock_guard<std::mutex> g(lock);if(!gate.armed&&!gate.active)return;batch=gate.release();acknowledged=false;idleMs=0;windowMs=0;}
    // Replay through the supported native-call API on the script fiber only.
    // Never replay an entity handle belonging to a now-different protagonist.
    if(batch.count)refreshPlayer();
    for(size_t i=0;i<batch.count;++i){
        auto c=batch.calls[i];
        const auto site=static_cast<uint32_t>(c.location);
        // Never synthesize a replacement actor or replay stale handles.
        const bool ownerSame=(playerA||playerB)&&c.ownerA==playerA&&c.ownerB==playerB;
        const bool playerActor=c.actorA==playerA&&c.actorB==playerB;
        if(!ownerSame||(!playerActor&&(!entityExists(c.actorA,c.actorB)||siteOf(c.actorA,c.actorB)!=site))){
            log("P4sc4lAlarm: replay skipped: actor/site no longer valid.");continue;
        }
        if(alarmActive(site)==1){log("P4sc4lAlarm: replay skipped: alarm already active.");continue;}
        replaying=true;nativeInit(kAlarm);nativePush64(c.location);nativePush64(c.actorA);nativePush64(c.actorB);nativeCall();replaying=false;
    }
    char msg[256];std::snprintf(msg,sizeof(msg),"{\"token\":\"%s\",\"reason\":\"%s\"}",batch.token.c_str(),reason);
    eventEmit("p4sc4l:dispatch:v8:finished",msg);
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
        if(first){{std::lock_guard<std::mutex> g(lock);trackedSite=0;sampleAt=0;}refreshPlayer();log("P4sc4lAlarm: robbery gate armed by Lua.");}
        char msg[128];std::snprintf(msg,sizeof(msg),"{\"token\":\"%s\"}",f[0].c_str());
        eventEmit("p4sc4l:dispatch:v8:armed",msg);
    }
}
void hello(const char*,const char*,void*){
    eventEmit("p4sc4l:dispatch:v8:ready",available?"true":"false");
    eventEmit("p4sc4l:dispatch:v8:incident-ready",incidentAvailable?"true":"false");
    eventEmit("p4sc4l:dispatch:v8:spawn-ready",spawnAvailable?"true":"false");
}
void reset(const char*,const char*,void*){if(available){release("session-change");std::lock_guard<std::mutex> g(lock);notices.reset();sampleAt=0;playerA=playerB=0;playerSite=0;}}

void scriptMain(){
    if(!LOAD(scriptWait)||!LOAD(getGameVersion)||!LOAD(getGameImage)||!LOAD(memRead)||!LOAD(hookInstall)||
       !LOAD(nativeInit)||!LOAD(nativePush64)||!LOAD(nativeCall)||!LOAD(nativeExists)||!LOAD(eventSubscribe)||
       !LOAD(eventEmit)||!LOAD(logLine))return;
    LOAD(gameState); // optional documented pause/loading state
    siteAvailable=nativeExists(kSite)!=FALSE;
    alarmStateAvailable=nativeExists(kActive)!=FALSE;
    entityExistsAvailable=nativeExists(kExists)!=FALSE;
    incidentAvailable=getGameVersion()==kBuild&&nativeExists(kPlayer)&&nativeExists(0x2BEDDB95C60D4E45ull)&&nativeExists(0xF6740262543ACD06ull)&&
        nativeExists(0xC6083B9EAAA46238ull)&&nativeExists(0x6FD10A05F266475Dull)&&nativeExists(0x37C62CA51CFFFBFFull)&&nativeExists(0x7042B9CCAD69C9ECull)&&nativeExists(0x6CD3654A4EA32D06ull);
    spawnAvailable=getGameVersion()==kBuild&&nativeExists(kPlayer)&&nativeExists(kSite)&&nativeExists(0xF6740262543ACD06ull)&&nativeExists(0x6C660BB25792A0F9ull)&&nativeExists(0x55DF89ED587EA8DFull)&&nativeExists(0x797223A4B608AE09ull);
    log(spawnAvailable?"P4sc4lAlarm: local spawn restriction natives present (behavior unverified).":"P4sc4lAlarm: local spawn restriction unavailable.");
    log(incidentAvailable?"P4sc4lAlarm: incident dispatch natives present (behavior unverified).":"P4sc4lAlarm: incident dispatch natives unavailable.");
    if(getGameVersion()==kBuild&&nativeExists(kAlarm)&&nativeExists(kPlayer)){
        try {
            uint8_t expected[16]{};void* target=resolveKnown(kAlarmRva,kAlarm,expected);
            if(target)log("P4sc4lAlarm: build-verified known alarm handler; full scan skipped.");
            else target=resolveAlarm(expected);
            if(target)
                available=hookInstall(self,target,reinterpret_cast<void*>(detour),reinterpret_cast<void**>(&original),expected,sizeof(expected))>0;
        }catch(...){available=false;}
    }
    log(available?"P4sc4lAlarm: experimental citywide robbery alarm detour installed; general dispatch unverified.":"P4sc4lAlarm: unsupported/conflicting native hook; standard alarms unchanged.");
    if(available){
        auto watch=[&](uint32_t rva,uint64_t id,Handler handler,Handler& orig,const char* name){
            uint8_t expected[16]{};void* target=resolveKnown(rva,id,expected);
            const bool ok=target&&hookInstall(self,target,reinterpret_cast<void*>(handler),reinterpret_cast<void**>(&orig),expected,sizeof(expected))>0;
            char msg[128];std::snprintf(msg,sizeof(msg),"P4sc4lAlarm: read-only observer %s: %s",name,ok?"installed":"unavailable");log(msg);
        };
        watch(kStateRva,kSiteState,detourState,originalState,"site-state");
        watch(kReactionRva,kReaction,detourReaction,originalReaction,"ped-reaction");
        watch(0x3E8F370,0xF787567009FC7988ull,detourCrime,originalCrime,"report-crime");
        watch(0x3E83980,0x5B81B0768A340DF4ull,detourDispatch,originalDispatch,"dispatch-create");
        watch(0x446A6E0,0xDE5C317E1F242342ull,detourElement,originalElement,"robbery-element-event");
    }
    const int sub=eventSubscribe(self,"p4sc4l:dispatch:v8:control",control,nullptr);
    const int hi=eventSubscribe(self,"p4sc4l:dispatch:v8:hello",hello,nullptr);
    log(sub>0&&hi>0?"P4sc4lAlarm: v8 event subscriptions ready.":"P4sc4lAlarm: event subscription failed.");
    if(sub<=0||hi<=0){available=false;incidentAvailable=false;spawnAvailable=false;}
    eventSubscribe(self,"mods_reloading",reset,nullptr);
    eventSubscribe(self,"player_died",reset,nullptr);
    eventSubscribe(self,"player_spawned",reset,nullptr);
    hello(nullptr,nullptr,nullptr);
    ULONGLONG last=GetTickCount64();unsigned playerMs=0;uint32_t lastUnmatched=0;bool lastActor=false;uint32_t lastObserved=0,lastHeld=0,lastStates=0,lastReactions=0,lastSite=0;int lastAlarm=-2;unsigned diagMs=0,idleAlarmMs=0;uint32_t lastTrace[4]{};
    for(;;){
        const auto now=GetTickCount64();unsigned dt=static_cast<unsigned>(std::min<ULONGLONG>(now-last,100));last=now;
        bool engaged=false;
        if(available){
            {std::lock_guard<std::mutex> g(lock);engaged=gate.armed||gate.active;}
            playerMs+=dt;
            // Idle sampling allows ordinary player-related alarm notices without
            // arming the gate. No heap scan or Lua per-frame polling.
            if(playerMs>=(engaged?100u:200u)){refreshPlayer();playerMs=0;}
            std::array<p4::Notice,16> pending{};
            size_t count=0;
            {std::lock_guard<std::mutex> g(lock);count=notices.drain(pending);}
            if(!gameState||!(gameState(nullptr)&kBlocked)){
                for(size_t i=0;i<count;++i){
                    const auto& n=pending[i];
                    char msg[100];std::snprintf(msg,sizeof(msg),"{\"site\":\"%08X\",\"intercepted\":%s}",n.site,n.intercepted?"true":"false");
                    eventEmit("p4sc4l:dispatch:v8:alarm-notice",msg);
                    char line[120];std::snprintf(line,sizeof(line),"P4sc4lAlarm: player-related report site=%08X intercepted=%s",n.site,n.intercepted?"yes":"no");log(line);
                }
            }
            if(engaged){
                bool expired=false;char msg[160]{},pass[160]{},stats[200]{},watch[200]{},trace[180]{};
                const bool playing=!gameState||!(gameState(nullptr)&kBlocked);
                uint32_t probeSite=0;diagMs+=dt;
                {std::lock_guard<std::mutex> g(lock);
                    if(diagMs>=500&&unmatched&&(unmatched!=lastUnmatched||unmatchedActor!=lastActor)){
                        std::snprintf(pass,sizeof(pass),"P4sc4lAlarm: passed normal alarm at %08X; player actor match=%s.",unmatched,unmatchedActor?"yes":"no");
                        lastUnmatched=unmatched;lastActor=unmatchedActor;
                    }
                    if(diagMs>=500&&(observed!=lastObserved||heldCalls!=lastHeld)){
                        std::snprintf(stats,sizeof(stats),"P4sc4lAlarm: alarm calls observed=%u held=%u site-matched=%u last argc=%d.",observed,heldCalls,siteMatchedCalls,lastArgc);
                        lastObserved=observed;lastHeld=heldCalls;
                    }
                    if(diagMs>=500){
                        if(std::memcmp(lastTrace,traceCounts,sizeof(lastTrace))!=0){
                            std::snprintf(trace,sizeof(trace),"P4sc4lAlarm: early path calls report=%u dispatch-create=%u element-event=%u (not player attribution)",traceCounts[0],traceCounts[2],traceCounts[3]);
                            std::memcpy(lastTrace,traceCounts,sizeof(lastTrace));
                        }
                        if(stateCount!=lastStates||reactionCount!=lastReactions){
                            std::snprintf(watch,sizeof(watch),"P4sc4lAlarm: observer state calls=%u site=%08X value=%u; reaction calls=%u site=%08X.",stateCount,lastStateSite,lastStateValue,reactionCount,lastReactionSite);
                            lastStates=stateCount;lastReactions=reactionCount;
                        }
                        probeSite=trackedSite?trackedSite:playerSite;diagMs=0;
                    }
                    if(playing)idleMs+=dt;notifyMs+=dt;
                    if(gate.active){if(playing)windowMs+=dt;}else windowMs=0;
                    // Lua owns the shared gameplay countdown. Native time is
                    // only a watchdog, not a second competing expiration clock.
                    expired=idleMs>5000||(gate.active&&(!acknowledged&&windowMs>5000));
                    if(gate.active&&!acknowledged&&(notifyMs>=500||notifyMs==dt)){
                        std::snprintf(msg,sizeof(msg),"{\"token\":\"%s\",\"kind\":\"robbery-report\",\"hash\":\"%08X\"}",gate.token.c_str(),gate.first);
                        notifyMs=0;
                    }
                }
                if(pass[0])log(pass);
                if(stats[0])log(stats);
                if(watch[0])log(watch);
                if(trace[0])log(trace);
                if(probeSite&&playing){
                    const int active=alarmActive(probeSite);
                    if(probeSite!=lastSite||active!=lastAlarm){
                        char line[128];std::snprintf(line,sizeof(line),"P4sc4lAlarm: site %08X alarm active=%s",probeSite,active==1?"true":active==0?"false":"unknown");
                        log(line);
                        if(active==1&&probeSite==lastSite&&lastAlarm==0){char note[120];std::snprintf(note,sizeof(note),"{\"site\":\"%08X\",\"intercepted\":false,\"stateOnly\":true}",probeSite);eventEmit("p4sc4l:dispatch:v8:alarm-notice",note);}
                        if(active==1){bool holding;{std::lock_guard<std::mutex> g(lock);holding=gate.active;}if(holding)log("P4sc4lAlarm: engine alarm flag active during held robbery calls; alternate path not intercepted.");}
                        lastSite=probeSite;lastAlarm=active;
                    }
                }
                if(expired)release("heartbeat-or-ack-lost");
                else if(msg[0]){log("P4sc4lAlarm: queued robbery event; notifying Lua.");eventEmit("p4sc4l:dispatch:v8:started",msg);}
            }else{
                notifyMs=0;idleAlarmMs+=dt;
                // Low-frequency baseline detects alternate normal alarms even
                // without a paid assignment. No per-frame calls while idle.
                if(idleAlarmMs>=500){
                    idleAlarmMs=0;uint32_t site=0;
                    {std::lock_guard<std::mutex> g(lock);site=playerSite;}
                    if(site&&(!gameState||!(gameState(nullptr)&kBlocked))){
                        const int active=alarmActive(site);
                        if(site==lastSite&&lastAlarm==0&&active==1){
                            char note[120];std::snprintf(note,sizeof(note),"{\"site\":\"%08X\",\"intercepted\":false,\"stateOnly\":true}",site);
                            eventEmit("p4sc4l:dispatch:v8:alarm-notice",note);
                            log("P4sc4lAlarm: alternate normal alarm flag transition.");
                        }
                        lastSite=site;lastAlarm=active;
                    }else{lastSite=0;lastAlarm=-2;}
                }
            }
        }
        scriptWait(engaged?0:100);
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
