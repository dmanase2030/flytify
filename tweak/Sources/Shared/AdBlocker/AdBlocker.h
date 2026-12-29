#ifndef AdBlocker_h
#define AdBlocker_h
#import <Foundation/Foundation.h>

extern BOOL g_bAdBlockerEnabled;

void AdBlocker_init(void);
void AdBlocker_cleanup(void);

NSUInteger AdBlocker_stoppedCount(void);
void AdBlocker_resetCounters(void);

BOOL AdBlocker_shouldBlockURL(NSURL *url);

#endif /* AdBlocker_h */