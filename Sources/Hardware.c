#include "Hardware.h"
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <math.h>

// MultitouchSupport private ABI. Keep the undocumented interface isolated.
typedef struct {
    int32_t frame;
    double time;
    int32_t path, state, finger, hand;
    float x,y,dx,dy;
    float quality;
    int32_t reserved;
    float angle, majorAxis, minorAxis;
    uint32_t rest[7];
} Touch;
_Static_assert(sizeof(Touch)==96 && offsetof(Touch,x)==32, "Unexpected touch layout");
typedef int (*Callback)(void *, Touch *, int, double, int);
static void *pad;
static void *actuator;
static int (*actuate)(void *, int, int, int, int);
static int (*closeActuator)(void *);

static void setupHaptics(void *lib) {
    int (*getID)(void *,uint64_t *) = dlsym(lib,"MTDeviceGetDeviceID");
    void *(*make)(uint64_t) = dlsym(lib,"MTActuatorCreateFromDeviceID");
    int (*openActuator)(void *) = dlsym(lib,"MTActuatorOpen");
    closeActuator = dlsym(lib,"MTActuatorClose");
    actuate = dlsym(lib,"MTActuatorActuate");
    uint64_t id = 0;
    if (!getID || !make || !openActuator || !closeActuator || !actuate ||
        getID(pad,&id) != 0 || !id) return;
    void *handle = make(id);
    if (!handle) return;
    if (openActuator(handle) == 0) actuator = handle;
    else CFRelease(handle);
}

int tickPad(void) {
    return actuator && actuate(actuator,4,0,0,0) == 0;
}

static void (*unregisterFrame)(void *,Callback);
static void (*stop)(void *);
static _Atomic(Frame) deliver;
// Once Swift rejects a gesture, skip its remaining frames until lift.
// A generation number keeps delayed main-queue decisions off newer touches.
static _Atomic(uint64_t) ignored;
static uint64_t sequence = 1;
static int touching;
void ignoreContact(uint64_t token) { ignored = token; }
static int receive(void *device, Touch *points, int n, double time, int frame) {
    Frame send = deliver;
    if (!send) return 0;
    int count=0, id=0, broad=0;
    float x=0,y=0;
    if(n<0 || n>16 || !points) n=0;
    for(int i=0;i<n;i++) {
        Touch p=points[i];
        if(p.state!=3 && p.state!=4) continue;
        if(!(p.x>=0 && p.x<=1 && p.y>=0 && p.y<=1)) continue;
        // A broad contact cancels the entire stroke, even if it later narrows.
        if (p.majorAxis >= 24 || p.minorAxis >= 15 ||
            p.majorAxis * p.minorAxis >= 225) broad=1;
        count++; id=p.path; x+=p.x; y+=p.y;
    }
    if (!count) {
        if (!touching) return 0;
        touching = 0;
        send(0,0,0,0,sequence,0);
        sequence++;
    } else {
        touching = 1;
        if (ignored != sequence) send(count,id,x/count,y/count,sequence,broad);
    }
    return 0;
}
int startPad(Frame handler) {
    if(pad) return 1;
    static void *lib;
    if(!lib) lib=dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",RTLD_LAZY);
    if(!lib) return -1;
    void *(*create)(void)=dlsym(lib,"MTDeviceCreateDefault");
    void (*reg)(void *,Callback)=dlsym(lib,"MTRegisterContactFrameCallback");
    void (*start)(void *,int)=dlsym(lib,"MTDeviceStart");
    unregisterFrame=dlsym(lib,"MTUnregisterContactFrameCallback");
    stop=dlsym(lib,"MTDeviceStop");
    if(!create || !reg || !start || !stop || !unregisterFrame) return -1;
    pad=create();
    if(!pad) return 0;
    setupHaptics(lib);
    sequence++;
    touching=0;
    deliver=handler;
    reg(pad,receive);
    start(pad,0);
    return 1;
}
void stopPad(void) {
    deliver=NULL;
    if(!pad) return;
    if (actuator) {
        closeActuator(actuator);
        CFRelease(actuator);
        actuator = NULL;
    }
    unregisterFrame(pad,receive);
    stop(pad);
    CFRelease(pad);
    pad=NULL;
}
static void *displaySymbol(const char *name) {
    static void *lib;
    if(!lib) lib=dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",RTLD_LAZY);
    return lib?dlsym(lib,name):NULL;
}
int readLight(uint32_t display,float *value) {
    int (*get)(uint32_t,float *)=displaySymbol("DisplayServicesGetBrightness");
    return get?get(display,value):-1;
}
int writeLight(uint32_t display,float value) {
    int (*set)(uint32_t,float)=displaySymbol("DisplayServicesSetBrightness");
    return set?set(display,value):-1;
}
