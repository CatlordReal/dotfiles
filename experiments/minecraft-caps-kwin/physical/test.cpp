#include <initializer_list>
#include "caps_policy.h"
#include <cassert>
#include <cstdio>
using namespace MinecraftCaps;
int main() {
 for(unsigned i=0;i<2048;++i) {
  auto bit=[&](int n){return bool(i&(1u<<n));};
  Evidence e{bit(0),bit(1),bit(2),bit(3),bit(4),bit(5),bit(6),bit(7),bit(8),bit(9),bit(10)};
  assert(e.eligible()==(i==2047));
  for(bool after:{false,true}) {
   Pair p;
   auto a=e.eligible()?Action::DeliverWithoutLock:Action::Stock;
   assert(p.decide(Edge::Down,false,e.eligible())==a);
   assert(p.rejectWhileHeld(Edge::Up,false)==e.eligible());
   assert(!p.rejectWhileHeld(Edge::Up,true));
   assert(p.rejectWhileHeld(Edge::Down,true)==e.eligible());
   assert(p.rejectWhileHeld(Edge::Repeat,false)==e.eligible());
   assert(p.decide(Edge::Repeat,true,after)==(e.eligible()?Action::Ignore:Action::Stock));
   assert(p.decide(Edge::Down,true,after)==(e.eligible()?Action::Ignore:Action::Stock));
   assert(p.decide(Edge::Up,true,after)==a);
   assert(!p.scoped);
   assert(p.decide(Edge::Up,false,true)==Action::Stock);
   assert(p.decide(Edge::Down,false,false)==Action::Stock);
  }
 }
 puts("2048 eligibility combinations, 4096 press/repeat/handoff/release sequences passed");
}
