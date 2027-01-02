// Offline GTA VI 1.0.2.1 / ViceHook. Standalone payment extension: no hooks,
// police APIs, memory writes, or alarm/dispatch subscriptions.
// Transaction ABI researched in VISE PR #403 (MIT, LICENSE-VISE.txt) and
// CarSlots src/buckme.hpp; see README.md for source and provenance.
#include <windows.h>
#include "payment_plan.hpp"
#include <charconv>
#include <cstdio>
#include <cstring>
#include <initializer_list>
#include <mutex>
#include <string>
#include <unordered_set>

namespace {
using namespace p4payment;
constexpr uint32_t build=1794606036, checking=0x545AA73A, currency=0x7C407083, reason=0x3B8F078A;
constexpr const char* response="p4sc4l:payment:v1:result";
HMODULE self{},vh{};
using Callback=void(*)(const char*,const char*,void*);
#define API(name, ret, ...) using name##Fn=ret(*)(__VA_ARGS__); name##Fn name{};
API(scriptRegister,void,HMODULE,void(*)())
API(scriptUnregister,void,HMODULE)
API(scriptWait,void,DWORD)
API(getGameVersion,uint32_t)
API(getGameImage,void*,size_t*)
API(memRead,BOOL,const void*,void*,size_t)
API(gameState,uint32_t,uint32_t*)
API(moneyGet,int64_t,int)
API(eventSubscribe,int,HMODULE,const char*,Callback,void*)
API(eventEmit,BOOL,const char*,const char*)
API(logLine,void,const char*)
#undef API
#define LOAD(name) (name=reinterpret_cast<name##Fn>(GetProcAddress(vh,#name)))
void log(const char* s){if(logLine)logLine(s);}
struct EngineApi {
    void* (*inventory)(){};
    const void* (*definition)(uint32_t){};
    uint32_t (*ready)(uint32_t,uint64_t){};
    uint64_t (*begin)(uint64_t,uint32_t,uint8_t,uint32_t){};
    uint8_t (*find)(uint64_t,uint32_t,int64_t,Slots*,const void*,void*){};
    uint8_t (*remove)(uint64_t,Removal*,uint8_t){};
    void (*commit)(uint64_t,uint32_t*,uint64_t*){};
    void (*release)(void*){};
    const uint32_t* invalid{};
} api;
bool match(const uint8_t* base,size_t size,size_t rva,std::initializer_list<uint8_t> expected){
    uint8_t got[12]{};
    return rva<=size&&expected.size()<=size-rva&&expected.size()<=sizeof(got)&&
        memRead(base+rva,got,expected.size())&&std::memcmp(got,expected.begin(),expected.size())==0;
}
bool resolve(){
    if(getGameVersion()!=build)return false;
    size_t size=0;auto* base=static_cast<uint8_t*>(getGameImage(&size));
    if(!base||size<0x0AB3CD84)return false;
    if(!match(base,size,0x2ede700,{0x48,0x8b,0x05,0x31,0x87,0xc7,0x07,0x48})||
       !match(base,size,0x3338d40,{0x56,0x48,0x8b,0x05,0x58,0xe8,0x87,0x07})||
       !match(base,size,0x129270,{0x48,0x89,0xd0,0x48,0x85,0xd2,0x74,0x0a})||
       !match(base,size,0x2ec2410,{0x48,0x83,0xec,0x28,0x89,0xd0,0x48,0x8d,0x54,0x24,0x27,0x44})||
       !match(base,size,0x2ec22c0,{0x41,0x57,0x41,0x56,0x41,0x54,0x56,0x57,0x53,0x48,0x81,0xec})||
       !match(base,size,0x5b66d00,{0xe9,0x8b,0xbc,0x21,0xfc,0xcc,0xcc,0xcc,0xcc,0xcc,0xcc,0xcc})||
       !match(base,size,0xdaaba0,{0x56,0x57,0x53,0x48,0x83,0xec,0x20,0x48,0x89,0xd6,0x49,0x8b})||
       !match(base,size,0x4d9c130,{0xe9,0x1b,0x00,0x00,0x00,0xcc,0xcc,0xcc,0xcc,0xcc,0xcc,0xcc}))return false;
    uint32_t invalid{};if(!memRead(base+0x0AB3CD80,&invalid,sizeof(invalid)))return false;
    api.inventory=reinterpret_cast<decltype(api.inventory)>(base+0x2ede700);
    api.definition=reinterpret_cast<decltype(api.definition)>(base+0x3338d40);
    api.ready=reinterpret_cast<decltype(api.ready)>(base+0x129270);
    api.begin=reinterpret_cast<decltype(api.begin)>(base+0x2ec2410);
    api.find=reinterpret_cast<decltype(api.find)>(base+0x2ec22c0);
    api.remove=reinterpret_cast<decltype(api.remove)>(base+0x5b66d00);
    api.commit=reinterpret_cast<decltype(api.commit)>(base+0xdaaba0);
    api.release=reinterpret_cast<decltype(api.release)>(base+0x4d9c130);
    api.invalid=reinterpret_cast<const uint32_t*>(base+0x0AB3CD80);
    return true;
}
struct Engine {
    uint64_t query;
    uint64_t begin(){auto tx=api.begin(query,reason,0,0);return tx>=0x10000?tx:0;}
    bool append(uint64_t tx,const Slot& s){
        Removal r{};std::memcpy(r.instance,s.instance,sizeof(r.instance));r.amount=s.amount;
        return api.remove(tx,&r,0)!=0;
    }
    void abort(uint64_t tx){
        auto table=*reinterpret_cast<const uintptr_t* const*>(tx);
        if(!table||!table[9]||!table[3])RaiseException(EXCEPTION_ACCESS_VIOLATION,0,0,nullptr);
        reinterpret_cast<void(*)(uint64_t)>(table[9])(tx);
        reinterpret_cast<void(*)(uint64_t,uint32_t)>(table[3])(tx,1);
    }
    bool commit(uint64_t tx,uint32_t& receipt){
        const auto none=*api.invalid;receipt=none;
        api.commit(query,&receipt,&tx);return receipt!=none;
    }
};
Result execute(int64_t fee,uint32_t& receipt){
    auto* inv=static_cast<uint8_t*>(api.inventory());if(!inv)return Result::rejected;
    uint32_t id{};uint64_t storage{},query{};
    if(!memRead(inv+0x0C,&id,sizeof(id))||!memRead(inv+0x10,&storage,sizeof(storage))||
       !memRead(inv+0x198,&query,sizeof(query))||query<0x10000||!api.ready(id,storage))return Result::rejected;
    const auto* account=api.definition(checking);if(!account)return Result::rejected;
    Slots slots{};slots.data=slots.own;
    auto result=Result::rejected;
    if(api.find(query,currency,fee,&slots,account,nullptr)){
        Engine engine{query};result=transact(engine,slots,fee,receipt);
    }
    if(slots.data&&slots.data!=slots.own)api.release(slots.data);
    return result;
}
// Isolate game ABI faults. No automatic retry or rollback after ambiguous
// submission; stop all later payment attempts until operator reconciliation.
Result guarded(int64_t fee,uint32_t& receipt){
    __try {return execute(fee,receipt);}
    __except(EXCEPTION_EXECUTE_HANDLER){return Result::uncertain;}
}
struct Request{std::string token;int64_t amount=0;};
std::mutex mx;
Request queued;
std::unordered_set<std::string> seen;
bool available=false,busy=false,locked=false;
void reply(const std::string& token,const char* status,int64_t before=-1,int64_t after=-1,uint32_t receipt=0){
    char json[240]{};
    std::snprintf(json,sizeof(json),"{\"token\":\"%s\",\"status\":\"%s\",\"before\":%lld,\"after\":%lld,\"receipt\":%u}",
        token.c_str(),status,static_cast<long long>(before),static_cast<long long>(after),receipt);
    eventEmit(response,json);
    char line[240]{};
    std::snprintf(line,sizeof(line),"P4sc4lPayment: %s token=%s before=%lld after=%lld receipt=%u",status,
        token.c_str(),static_cast<long long>(before),static_cast<long long>(after),receipt);log(line);
}
void hello(const char*,const char*,void*){
    bool ready;{std::lock_guard<std::mutex> g(mx);ready=available&&!locked;}
    eventEmit("p4sc4l:payment:v1:ready",ready?"true":"false");
}
void request(const char*,const char* json,void*){
    if(!json)return;
    std::string msg(json);if(msg.size()<5||msg.size()>80)return;
    if(msg.front()=='"'&&msg.back()=='"')msg=msg.substr(1,msg.size()-2);
    auto sep=msg.find('|');if(sep==std::string::npos||sep==0||sep>48)return;
    std::string token=msg.substr(0,sep);if(token.find_first_not_of("0123456789-")!=std::string::npos)return;
    int64_t fee=0;auto parsed=std::from_chars(msg.data()+sep+1,msg.data()+msg.size(),fee);
    if(parsed.ec!=std::errc{}||parsed.ptr!=msg.data()+msg.size()||fee!=10000)return;
    bool refuse=false;
    {
        std::lock_guard<std::mutex> g(mx);
        if(seen.count(token))return; // identical request can never debit twice
        if(seen.size()>=4096){locked=true;refuse=true;}
        else {
            seen.insert(token);
            if(!available||locked||busy)refuse=true;
            else {queued={token,fee};busy=true;}
        }
    }
    if(refuse)reply(token,"rejected");
}
bool safeState(){
    uint32_t flags=gameState(nullptr);
    return (flags&~1024u)==0; // phone is permitted; pause/loading/shop/switch are not
}
void worker(){
    if(!LOAD(scriptWait)||!LOAD(getGameVersion)||!LOAD(getGameImage)||!LOAD(memRead)||
       !LOAD(gameState)||!LOAD(moneyGet)||!LOAD(eventSubscribe)||!LOAD(eventEmit)||!LOAD(logLine))return;
    {std::lock_guard<std::mutex> g(mx);available=resolve();}
    if(eventSubscribe(self,"p4sc4l:payment:v1:hello",hello,nullptr)<=0||
       eventSubscribe(self,"p4sc4l:payment:v1:request",request,nullptr)<=0)return;
    log(available?"P4sc4lPayment: multi-stack transaction ABI verified":"P4sc4lPayment: unsupported transaction ABI; payment disabled");
    for(;;){
        Request job;
        {std::lock_guard<std::mutex> g(mx);if(!queued.token.empty()){job=queued;queued={};}}
        if(!job.token.empty()){
            int64_t before=-1,after=-1;uint32_t receipt=0;
            const char* status="rejected";
            if(safeState()){
                before=moneyGet(2);
                // Keep one dollar in the account, consistent with ViceHook.
                if(before>job.amount){
                    auto result=guarded(job.amount,receipt);
                    if(result==Result::uncertain)status="uncertain";
                    if(result==Result::submitted){
                        status="uncertain";
                        const auto deadline=GetTickCount64()+6000;
                        while(GetTickCount64()<deadline){
                            if(!safeState())break;
                            after=moneyGet(2);
                            if(after==before-job.amount){status="verified";break;}
                            scriptWait(150);
                        }
                    }
                }
            }
            {std::lock_guard<std::mutex> g(mx);if(std::strcmp(status,"uncertain")==0)locked=true;busy=false;}
            reply(job.token,status,before,after,receipt);
        }
        scriptWait(100);
    }
}
}
BOOL APIENTRY DllMain(HMODULE module,DWORD why,LPVOID){
    if(why==DLL_PROCESS_ATTACH){
        self=module;DisableThreadLibraryCalls(module);vh=GetModuleHandleW(L"ViceHook.dll");
        if(vh&&LOAD(scriptRegister)&&LOAD(scriptUnregister))scriptRegister(module,worker);
    }else if(why==DLL_PROCESS_DETACH&&scriptUnregister)scriptUnregister(module);
    return TRUE;
}
