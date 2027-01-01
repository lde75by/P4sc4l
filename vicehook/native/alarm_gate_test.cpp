#include "alarm_gate.hpp"
#include <cassert>
#include <iostream>
int main() {
    p4::Gate g;
    std::array<uint32_t,32> ids{0x77F7D5B4,0x12345678};
    assert(g.arm("job1",ids,2,180));
    assert(!g.hold({0xDEADBEEF,7,9},7,9));
    assert(!g.hold({0x77F7D5B4,8,9},7,9));
    assert(g.hold({0x277F7D5B4,7,9},7,9));
    assert(g.active && !g.armed && g.first==0x77F7D5B4 && g.duration==180);
    assert(g.arm("job1",ids,2,300)); assert(g.duration==180);
    assert(g.hold({0x177F7D5B4,7,9},7,9));
    assert(g.hold({0x12345678,7,9},7,9));
    assert(!g.arm("job2",ids,2,180));
    auto batch=g.release();
    assert(batch.count==2 && batch.calls[0].location==0x277F7D5B4);
    assert(!g.hold({0x77F7D5B4,7,9},7,9));
    assert(!g.arm("job1",ids,2,180));
    assert(g.arm("job2",ids,2,120));
    assert(g.release().count==0);
    std::cout << "Native alarm gate tests passed\n";
}
