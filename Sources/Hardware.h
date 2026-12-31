#include <stdint.h>
typedef void (*Frame)(int count, int identity, float x, float y, uint64_t sequence, int broad);
void configureEdges(uint16_t left, uint16_t right, uint16_t top, uint16_t bottom);
uint64_t latestContact(void);
void ignoreContact(uint64_t sequence);
int startPad(Frame handler);
void stopPad(void);
int readLight(uint32_t display, float *value);
int writeLight(uint32_t display, float value);
int tickPad(void);
int keyboardLevel(float *level, int write);
int strongTick(void);
uint32_t audioProcess(int pid);
int beginMix(int pid, uint32_t device, float initial);
void changeGain(float level);
int mixStatus(void);
void endMix(void);
int activeAudioPIDs(int *pids, int capacity);
int sendPlaybackCommand(int pauseOnly);
