#pragma once
#include <array>
#include <cstdint>
#include <cstddef>
#include <string>

namespace p4 {
struct Call { uint64_t location{}, actorA{}, actorB{}, ownerA{}, ownerB{}; };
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
        if ((!armed && !active) || !(playerA || playerB) || !(call.actorA||call.actorB)) return false;
        const bool sameActor=call.actorA==playerA && call.actorB==playerB;
        // An NPC can trigger a robbery alarm. Only accept that actor when a
        // fresh native sample identifies the exact same site as the player.
        if (!sameActor && (!playerSite || playerSite!=static_cast<uint32_t>(call.location))) return false;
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
