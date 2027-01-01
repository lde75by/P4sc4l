#pragma once
#include <array>
#include <cstdint>
#include <cstddef>
#include <string>

namespace p4 {
struct Call { uint64_t location{}, actorA{}, actorB{}; };
struct Batch { std::array<Call,32> calls{}; size_t count{}; std::string token; };

// All access is serialized by the adapter. No game calls, allocation, or waits
// in hold(); the game thread either queues the original scalar arguments or
// passes through unchanged.
class Gate {
public:
    bool arm(const std::string& id, const std::array<uint32_t,32>& ids, size_t count, unsigned sec) {
        if (id.empty() || !count || count>ids.size() || sec<120 || sec>300) return false;
        if (id==token && (armed || active || spent)) return armed || active; // no restart after a used window
        if (armed || active) return false;
        token=id; hashes=ids; size=count; duration=sec; armed=true; spent=false; return true;
    }
    bool hold(Call call, uint64_t playerA, uint64_t playerB) noexcept {
        if ((!armed && !active) || !(playerA || playerB) ||
            call.actorA!=playerA || call.actorB!=playerB) return false;
        const auto key=static_cast<uint32_t>(call.location);
        bool match=false;
        for (size_t i=0;i<size;++i) if (hashes[i]==key) { match=true; break; }
        if (!match) return false;
        for (size_t i=0;i<pending.count;++i)
            if (static_cast<uint32_t>(pending.calls[i].location)==key) return true;
        if (pending.count==pending.calls.size()) return false;
        pending.calls[pending.count++]=call;
        if (armed) { armed=false;active=true;first=key; }
        return true;
    }
    Batch release() {
        Batch result=pending; result.token=token; pending={};
        if(active)spent=true;
        armed=false;active=false;first=0;size=0;duration=0;
        return result;
    }
    bool armed{},active{};
    uint32_t first{};
    unsigned duration{};
    std::string token;
private:
    std::array<uint32_t,32> hashes{};
    size_t size{};
    bool spent{};
    Batch pending{};
};
}
