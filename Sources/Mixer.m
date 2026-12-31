#include <unistd.h>
#import <Foundation/Foundation.h>
#import <CoreAudio/CoreAudio.h>
#import <CoreAudio/AudioHardwareTapping.h>
#import <CoreAudio/CATapDescription.h>
#include <stdatomic.h>
#include <math.h>

// This route is created only after the user explicitly selects one live
// audio process. Never combine input devices or microphone buffers with a tap.
static AudioObjectID outputRoute, processTap;
static AudioDeviceIOProcID procedure;
static _Atomic(float) gain = 1;
static _Atomic(int) routeState;
static float previous = 1;

static OSStatus renderGain(AudioDeviceID device, const AudioTimeStamp *now,
    const AudioBufferList *input, const AudioTimeStamp *inputTime,
    AudioBufferList *output, const AudioTimeStamp *outputTime, void *client) {
    if (!input || !output || input->mNumberBuffers != 1 || output->mNumberBuffers != 1) {
        routeState = -1;
        return noErr;
    }
    const AudioBuffer *src = &input->mBuffers[0];
    AudioBuffer *dst = &output->mBuffers[0];
    if (!src->mData || !dst->mData || src->mNumberChannels != 2 || dst->mNumberChannels != 2 ||
        src->mDataByteSize != dst->mDataByteSize || !src->mDataByteSize) {
        routeState = -1;
        return noErr;
    }
    const float *in = src->mData;
    float *out = dst->mData;
    unsigned frames = src->mDataByteSize / (2 * sizeof(float));
    const float target = gain;
    for (unsigned i=0;i<frames;i++) {
        float factor = previous + (target-previous)*((float)(i+1)/frames);
        out[2*i] = in[2*i]*factor;
        out[2*i+1] = in[2*i+1]*factor;
    }
    previous = target;
    if (routeState == 0) routeState = 1;
    return noErr;
}

void endMix(void) {
    if (procedure) {
        AudioDeviceStop(outputRoute,procedure);
        AudioDeviceDestroyIOProcID(outputRoute,procedure);
        procedure = NULL;
    }
    if (outputRoute) AudioHardwareDestroyAggregateDevice(outputRoute);
    if (@available(macOS 14.2,*)) {
        if (processTap) AudioHardwareDestroyProcessTap(processTap);
    }
    outputRoute = processTap = 0;
    routeState = 0;
}
int mixStatus(void) { return routeState; }
void changeGain(float level) { if (isfinite(level)) gain = fmaxf(0,fminf(1,level)); }

uint32_t audioProcess(int pid) {
    if (@available(macOS 14.2,*)) {
        AudioObjectPropertyAddress addr = {kAudioHardwarePropertyTranslatePIDToProcessObject,kAudioObjectPropertyScopeGlobal,0};
        AudioObjectID result = 0;
        UInt32 size = sizeof(result);
        if (!AudioObjectGetPropertyData(kAudioObjectSystemObject,&addr,sizeof(pid),&pid,&size,&result)) return result;
    }
    return 0;
}

static BOOL stereoFloat(AudioObjectID device,AudioObjectPropertyScope scope) {
    AudioObjectPropertyAddress a = {kAudioDevicePropertyStreams,scope,0};
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(device,&a,0,NULL,&size) || size != sizeof(AudioObjectID)) return NO;
    AudioObjectID stream;
    if (AudioObjectGetPropertyData(device,&a,0,NULL,&size,&stream)) return NO;
    a = (AudioObjectPropertyAddress){kAudioStreamPropertyVirtualFormat,kAudioObjectPropertyScopeGlobal,0};
    AudioStreamBasicDescription fmt = {0};
    size = sizeof(fmt);
    return !AudioObjectGetPropertyData(stream,&a,0,NULL,&size,&fmt) &&
        fmt.mFormatID == kAudioFormatLinearPCM && (fmt.mFormatFlags & kAudioFormatFlagIsFloat) &&
        fmt.mChannelsPerFrame == 2 && fmt.mBitsPerChannel == 32 && fmt.mBytesPerFrame == 8;
}

int beginMix(int pid, uint32_t device, float initial) {
    endMix();
    if (@available(macOS 14.2,*)) {
        AudioObjectID process = audioProcess(pid);
        if (!process || !device) return -1;
        AudioObjectPropertyAddress a = {kAudioDevicePropertyDeviceUID,kAudioObjectPropertyScopeGlobal,0};
        CFStringRef uid = NULL;
        UInt32 size = sizeof(uid);
        if (AudioObjectGetPropertyData(device,&a,0,NULL,&size,&uid) || !uid) return -2;
        NSString *speaker = CFBridgingRelease(uid);
        CATapDescription *tap = [[CATapDescription alloc] initStereoMixdownOfProcesses:@[@(process)]];
        tap.name = @"EdgeSlide";
        tap.privateTap = YES;
        tap.muteBehavior = CATapMutedWhenTapped;
        if (AudioHardwareCreateProcessTap(tap,&processTap)) return -3;
        NSDictionary *description = @{
            @kAudioAggregateDeviceUIDKey:NSUUID.UUID.UUIDString,
            @kAudioAggregateDeviceNameKey:@"EdgeSlide",
            @kAudioAggregateDeviceIsPrivateKey:@YES,
            @kAudioAggregateDeviceMainSubDeviceKey:speaker,
            @kAudioAggregateDeviceSubDeviceListKey:@[@{@kAudioSubDeviceUIDKey:speaker,
                @kAudioSubDeviceInputChannelsKey:@0}],
            @kAudioAggregateDeviceTapListKey:@[@{@kAudioSubTapUIDKey:tap.UUID.UUIDString,
                @kAudioSubTapDriftCompensationKey:@YES}],
            @kAudioAggregateDeviceTapAutoStartKey:@YES
        };
        if (AudioHardwareCreateAggregateDevice((__bridge CFDictionaryRef)description,&outputRoute)) {
            endMix(); return -4;
        }
        if (!stereoFloat(outputRoute,kAudioDevicePropertyScopeOutput) ||
            !stereoFloat(outputRoute,kAudioDevicePropertyScopeInput)) {
            endMix(); return -5;
        }
        changeGain(initial);
        previous = gain;
        if (AudioDeviceCreateIOProcID(outputRoute,renderGain,NULL,&procedure) ||
            AudioDeviceStart(outputRoute,procedure)) {
            endMix(); return -6;
        }
        return 0;
    }
    return -7;
}

int activeAudioPIDs(int *pids, int capacity) {
    if (@available(macOS 14.2,*)) {
        AudioObjectPropertyAddress addr = {kAudioHardwarePropertyProcessObjectList,kAudioObjectPropertyScopeGlobal,0};
        UInt32 bytes = 0;
        if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject,&addr,0,NULL,&bytes) || !bytes) return 0;
        NSMutableData *data = [NSMutableData dataWithLength:bytes];
        if (AudioObjectGetPropertyData(kAudioObjectSystemObject,&addr,0,NULL,&bytes,data.mutableBytes)) return 0;
        const AudioObjectID *list = data.bytes;
        int n = 0;
        for (UInt32 i=0;i<bytes/sizeof(AudioObjectID) && n<capacity;i++) {
            UInt32 playing=0,size=sizeof(playing);
            addr.mSelector = kAudioProcessPropertyIsRunningOutput;
            if (AudioObjectGetPropertyData(list[i],&addr,0,NULL,&size,&playing) || !playing) continue;
            addr.mSelector = kAudioProcessPropertyPID;
            int pid=0;
            if (!AudioObjectGetPropertyData(list[i],&addr,0,NULL,&size,&pid) && pid>0 && pid!=getpid()) pids[n++]=pid;
        }
        return n;
    }
    return 0;
}
