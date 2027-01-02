#pragma once
#include <cstddef>
#include <cstdint>

namespace p4payment {
// Exact, bounded plan: never commit a partial payment or overdraw a tier.
struct Slot {
    std::uint8_t header[16], instance[16];
    std::int64_t amount;
    std::uint8_t tail[16];
};
struct alignas(16) Slots {
    std::uint32_t capacity=4,count=0;
    Slot* data=nullptr;
    Slot own[4]{};
};
struct Removal {
    std::uint64_t reserved[2]{};
    std::uint32_t reason=0x3B8F078A,flags=0;
    std::uint8_t instance[16]{};
    std::int64_t amount=0;
    std::uint32_t item=0x7C407083,pad=0;
};
static_assert(sizeof(Slot)==0x38 && offsetof(Slot,amount)==0x20 && offsetof(Slots,own)==0x10);
static_assert(sizeof(Removal)==0x38 && offsetof(Removal,instance)==0x18 &&
    offsetof(Removal,amount)==0x28 && offsetof(Removal,item)==0x30);
inline bool exact(const Slots& slots,std::int64_t wanted) noexcept {
    if(wanted<=0||!slots.data||!slots.count||slots.count>64||slots.count>slots.capacity||
        (slots.data==slots.own&&slots.count>4))return false;
    for(std::uint32_t i=0;i<slots.count;++i){
        auto part=slots.data[i].amount;
        if(part<0||part>wanted)return false;
        wanted-=part;
    }
    return wanted==0;
}
enum class Result { rejected,submitted,uncertain };
// The adapter owns engine begin/append/abort/commit; this pure orchestration
// is also exercised by the portable test without touching game memory.
template<class Engine> Result transact(Engine& e,const Slots& slots,std::int64_t fee,std::uint32_t& receipt) {
    if(!exact(slots,fee))return Result::rejected;
    auto tx=e.begin();
    if(!tx)return Result::rejected;
    for(std::uint32_t i=0;i<slots.count;++i){
        if(!slots.data[i].amount)continue;
        if(!e.append(tx,slots.data[i])) {
            e.abort(tx);
            return Result::rejected;
        }
    }
    return e.commit(tx,receipt)?Result::submitted:Result::uncertain;
}
}
