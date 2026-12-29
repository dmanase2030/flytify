#ifndef PremiumSpoofer_h
#define PremiumSpoofer_h

#import <Foundation/Foundation.h>

// Premium feature states
extern BOOL g_bPremiumEnabled;
extern BOOL g_bOfflineEnabled;
extern BOOL g_bAdFreeEnabled;

// State accessors
BOOL premiumSpoofer_isPremium(void);
BOOL premiumSpoofer_isOfflineEnabled(void);
BOOL premiumSpoofer_isAdFreeEnabled(void);

// Initialize the spoofer - hook premium checks
void PremiumSpoofer_init(void);

// Restore original implementations
void PremiumSpoofer_cleanup(void);

#endif /* PremiumSpoofer_h */