#pragma once
#include <array>
#include <cstdint>
#include <cstddef>
#include <string>

namespace p4 {
struct Call { uint64_t location{}, actorA{}, actorB{}, ownerA{}, ownerB{}; };
inline bool matches(Call c,uint64_t a,uint64_t b,uint32_t site) noexcept {
    return uint32_t(c.location)!=0 && (a||b) && (c.actorA||c.actorB) &&
        ((c.actorA==a && c.actorB==b) || (site && site==uint32_t(c.location)));
}
struct Notice { uint32_t site{}; bool intercepted{}; uint64_t at{}; };
// Fixed storage, coalesced by site and outcome; callers hold the adapter lock.
class Notices {
    std::array<Notice,16> recent{}, queue{}; size_t next{}, count{};
public:
    void push(uint32_t site,bool intercepted,uint64_t at) noexcept {
        if(!site || count==queue.size()) return;
        for(const auto& n:recent) if(n.site==site && n.intercepted==intercepted && at-n.at<15000) return;
        Notice n{site,intercepted,at}; recent[next++%recent.size()]=n; queue[count++]=n;
    }
    size_t drain(std::array<Notice,16>& out) noexcept { out=queue; auto n=count; count=0; return n; }
    void reset() noexcept { recent={};queue={};count=next=0; }
};
struct Batch { std::array<Call,32> calls{}; size_t count{}; std::string token; };

// All access is serialized by the adapter. No game calls, allocation, or waits
// in hold(); the game thread either queues the original scalar arguments or
// passes through unchanged.
class Gate {
public:
    bool arm(const std::string& id, unsigned sec) {
        if (id.empty() || sec<120 || sec>300) return false;
        if (id==token && (armed || active || spent)) return armed || active; // no restart after a used window
        if (armed || active) return false;
        token=id; duration=sec; armed=true; spent=false; return true;
    }
    bool hold(Call call, uint64_t playerA, uint64_t playerB, uint32_t playerSite=0) noexcept {
        if ((!armed && !active) || !matches(call,playerA,playerB,playerSite)) return false;
        // An NPC can trigger a robbery alarm. Only accept that actor when a
        // fresh native sample identifies the exact same site as the player.
        call.ownerA=playerA;call.ownerB=playerB;
        const auto key=static_cast<uint32_t>(call.location);
        // A nonzero location identifies an observed in-game robbery report.
        // No bank or branch restriction; this is not a universal dispatch hook.
        if (!key) return false;
        for (size_t i=0;i<pending.count;++i)
            if (static_cast<uint32_t>(pending.calls[i].location)==key) return true;
        if (pending.count==pending.calls.size()) return false;
        pending.calls[pending.count++]=call;
        if (armed) { armed=false;active=true;first=key; }
        return true;
    }
    Batch release() {
        Batch result=pending; result.token=token; pending={};
        if(armed||active)spent=true;
        armed=false;active=false;first=0;duration=0;
        return result;
    }
    bool armed{},active{};
    uint32_t first{};
    unsigned duration{};
    std::string token;
private:
    bool spent{};
    Batch pending{};
};
}
