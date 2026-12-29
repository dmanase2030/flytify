#ifndef PremiumSpoofer_h
#define PremiumSpoofer_h

#import <Foundation/Foundation.h>

// Premium feature states
extern BOOL g_bPremiumEnabled;
extern BOOL g_bOfflineEnabled;
extern BOOL g_bAdFreeEnabled;

// Initialize the spoofer - hook premium checks
void PremiumSpoofer_init(void);

// Cleanup hooks
void PremiumSpoofer_cleanup(void);

#endif /* PremiumSpoofer_h */