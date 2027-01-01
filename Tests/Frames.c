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
    assert(contactActive(old));
    ignoreContact(old);
    for(int i=0;i<1000;i++) receive(NULL,&t,1,0,i);
    assert(calls==1);
    receive(NULL,NULL,0,0,0);
    receive(NULL,NULL,0,0,0);
    assert(calls==2 && !contactActive(old));
    t.x=.02;
    receive(NULL,&t,1,0,0);
    ignoreContact(old);
    receive(NULL,&t,1,0,0);
    assert(calls==4 && current!=old && !palm);
    assert(!contactActive(old) && contactActive(current));
    t.majorAxis=12; t.minorAxis=8;
    receive(NULL,&t,1,0,0);
    assert(!palm);
    t.majorAxis=21; t.minorAxis=12;
    receive(NULL,&t,1,0,0);
    assert(palm);
    t.majorAxis=25; t.minorAxis=6;
    receive(NULL,&t,1,0,0);
    assert(palm);

    receive(NULL,NULL,0,0,0);
    int baseline = calls;
    configureEdges(100, 150, 80, 50);
    t = (Touch){.state=4,.path=1,.x=.5,.y=.5};
    for (int i=0;i<1000;i++) {
        receive(NULL,&t,1,0,0);
        t.x=.01; // Moving into an edge after touchdown must not activate it.
        for(int j=0;j<20;j++) receive(NULL,&t,1,0,j);
        receive(NULL,NULL,0,0,0);
        t.x=.5;
    }
    assert(calls==baseline);
    assert(latestContact()==current+1000);
    float positions[][2]={{.09,.5},{.86,.5},{.5,.93},{.5,.04}};
    for (int i=0;i<4;i++) {
        t.x=positions[i][0]; t.y=positions[i][1];
        receive(NULL,&t,1,0,0);
        receive(NULL,NULL,0,0,0);
    }
    assert(calls==baseline+8);
    configureEdges(0,0,0,0);
    receive(NULL,&t,1,0,0);
    configureEdges(UINT16_MAX,UINT16_MAX,UINT16_MAX,UINT16_MAX);
    receive(NULL,&t,1,0,0);
    receive(NULL,NULL,0,0,0);
    assert(calls==baseline+8);
    t.x=t.y=.5;
    receive(NULL,&t,1,0,0);
    configureEdges(0,0,0,0);
    receive(NULL,NULL,0,0,0);
    assert(calls==baseline+10);
}
