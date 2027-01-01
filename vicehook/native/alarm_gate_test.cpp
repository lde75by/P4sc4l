#include "alarm_gate.hpp"
#include <cassert>
#include <iostream>
int main() {
    p4::Gate g;
    assert(g.arm("job1",180));
    assert(!g.hold({0,7,9},7,9));
    assert(!g.hold({0x77F7D5B4,8,9},7,9));
    assert(g.hold({0x277F7D5B4,7,9},7,9));
    assert(g.active && !g.armed && g.first==0x77F7D5B4 && g.duration==180);
    assert(g.arm("job1",300)); assert(g.duration==180);
    assert(g.hold({0x177F7D5B4,7,9},7,9));
    assert(!g.hold({0x12345678,8,9},7,9,0x99999999));
    assert(g.hold({0x12345678,8,9},7,9,0x12345678)); // NPC in exact player site
    assert(!g.hold({0xABCDEF12,0,0},7,9,0xABCDEF12));
    assert(g.hold({0x12345678,7,9},7,9));
    assert(g.hold({0xDEADBEEF,7,9},7,9));
    assert(!g.arm("job2",180));
    auto batch=g.release();
    assert(batch.count==3 && batch.calls[0].location==0x277F7D5B4);
    assert(batch.calls[1].actorA==8 && batch.calls[1].ownerA==7);
    assert(!g.hold({0x77F7D5B4,7,9},7,9));
    assert(!g.arm("job1",180));
    assert(g.arm("job2",120));
    assert(g.release().count==0);
    assert(!g.arm("job2",120)); // an expired armed token cannot restart
    assert(g.arm("job3",120));
    std::cout << "Native alarm gate tests passed\n";
}
