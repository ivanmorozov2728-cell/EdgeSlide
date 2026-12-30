#include <stdint.h>
typedef void (*Frame)(int count, int identity, float x, float y, uint64_t sequence, int broad);
void ignoreContact(uint64_t sequence);
int startPad(Frame handler);
void stopPad(void);
int readLight(uint32_t display, float *value);
int writeLight(uint32_t display, float value);
int tickPad(void);
