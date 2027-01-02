#include "payment_plan.hpp"
#include <cassert>
#include <iostream>
using namespace p4payment;
struct Fake {
    int starts=0,appends=0,aborts=0,commits=0,failAt=0;
    bool commitOk=true;
    std::int64_t amount=0;
    std::uint64_t begin(){++starts;return 1;}
    bool append(std::uint64_t,const Slot& s){++appends;amount+=s.amount;return appends!=failAt;}
    void abort(std::uint64_t){++aborts;}
    bool commit(std::uint64_t,std::uint32_t& id){++commits;id=4;return commitOk;}
};
int main(){
    Slots s{};s.data=s.own;s.count=3;s.own[0].amount=4000;s.own[1].amount=5000;s.own[2].amount=1000;
    std::uint32_t id=0;Fake f;
    assert(transact(f,s,10000,id)==Result::submitted&&f.amount==10000&&f.commits==1&&id==4);
    Fake reject;reject.failAt=2;
    assert(transact(reject,s,10000,id)==Result::rejected&&reject.aborts==1&&reject.commits==0);
    Fake uncertain;uncertain.commitOk=false;
    assert(transact(uncertain,s,10000,id)==Result::uncertain&&uncertain.commits==1);
    Fake shortfall;s.own[2].amount=999;
    assert(transact(shortfall,s,10000,id)==Result::rejected&&shortfall.starts==0);
    s.own[2].amount=1001;assert(!exact(s,10000));
    s.own[2].amount=-1;assert(!exact(s,10000));
    s.count=5;assert(!exact(s,10000));
    s.count=1;s.own[0].amount=10000;assert(exact(s,10000));
    std::cout<<"Payment plan tests passed\n";
}
