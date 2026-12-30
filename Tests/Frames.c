#include "../Sources/Hardware.c"
#include <assert.h>
static int calls, palm;
static uint64_t current;
static void capture(int n, int id, float x, float y, uint64_t token, int broad) {
    palm = broad;
    calls++;
    current = token;
}
int main(void) {
    deliver = capture;
    Touch t = {.state=4,.path=1,.x=.5,.y=.5};
    receive(NULL,&t,1,0,0);
    uint64_t old = current;
    ignoreContact(old);
    for(int i=0;i<1000;i++) receive(NULL,&t,1,0,i);
    assert(calls==1);
    receive(NULL,NULL,0,0,0);
    receive(NULL,NULL,0,0,0);
    assert(calls==2);
    t.x=.02;
    receive(NULL,&t,1,0,0);
    ignoreContact(old);
    receive(NULL,&t,1,0,0);
    assert(calls==4 && current!=old && !palm);
    t.majorAxis=12; t.minorAxis=8;
    receive(NULL,&t,1,0,0);
    assert(!palm);
    t.majorAxis=21; t.minorAxis=12;
    receive(NULL,&t,1,0,0);
    assert(palm);
    t.majorAxis=25; t.minorAxis=6;
    receive(NULL,&t,1,0,0);
    assert(palm);
}
