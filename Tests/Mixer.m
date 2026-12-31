#import "../Sources/Mixer.m"
#include <assert.h>

int main(void) {
    float source[] = {1,-1,0.8,-0.8,0.6,-0.6,1,-1};
    float result[8] = {0};
    AudioBufferList in = {1,{{2,sizeof(source),source}}};
    AudioBufferList out = {1,{{2,sizeof(result),result}}};
    changeGain(0.5);
    renderGain(0,NULL,&in,NULL,&out,NULL,NULL);
    assert(result[6]==0.5 && result[7]==-0.5 && result[0]<1 && result[0]>0.5);
    renderGain(0,NULL,&in,NULL,&out,NULL,NULL);
    for(int i=0;i<8;i++) assert(result[i]==source[i]*0.5);
    changeGain(-0.2);
    renderGain(0,NULL,&in,NULL,&out,NULL,NULL);
    assert(result[6]==0 && result[7]==0);
    in.mBuffers[0].mNumberChannels=1;
    renderGain(0,NULL,&in,NULL,&out,NULL,NULL);
    assert(mixStatus()==-1);
    puts("Audio gain, ramp, mute and format checks passed");
}
