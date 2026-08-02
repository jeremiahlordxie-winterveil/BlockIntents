//
//  BlockIntents.c
//  LiveContainer injection tweak
//
//  Purpose:  Prevent a crash when WeChat runs inside LiveContainer.
//
//  Problem:  WeChat requires the `com.apple.developer.siri` entitlement.
//            A personal developer certificate does not grant that entitlement,
//            so at runtime WeChat queries it via the Security framework and,
//            on receiving an unexpected value / handler, crashes on launch.
//
//  Solution: Hook `SecTaskCopyValueForEntitlement` (and its `WithError`
//            variant) with fishhook, and return NULL for every entitlement
//            whose name starts with `com.apple.developer.siri`.  Returning a
//            clean "missing" answer lets WeChat's own fallback path run
//            instead of hitting the entitlement-mismatch crash.
//
//  Usage:    Build as BlockIntents.dylib and load it into WeChat via
//            LiveContainer's dylib injection mechanism
//            (Settings -> Tweak injection / DYLD_INSERT_LIBRARIES).
//

#include <Security/Security.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>
#include <string.h>
#include <stdio.h>

#include "fishhook/fishhook.h"

// ---------------------------------------------------------------------------
//  Private SPI declarations
//
//  SecTask / SecTaskCopyValueForEntitlement* are *private* Security-framework
//  APIs: they are NOT part of the public iOS SDK headers, so we declare them
//  here ourselves. The functions are resolved at runtime from the Security
//  framework (which is present on every device), so no link-time symbols are
//  required.
// ---------------------------------------------------------------------------

typedef struct __SecTask SecTask;
typedef struct __SecTask *SecTaskRef;

// The legacy API (macOS <=11 / iOS <=14). On newer OSes it simply forwards to
// the WithError variant.
extern CFTypeRef SecTaskCopyValueForEntitlement(
    SecTaskRef task,
    CFStringRef entitlement,
    CFErrorRef *optionalErr)
    __attribute__((weak_import));

// The modern API (macOS 12+ / iOS 15+).
extern CFTypeRef SecTaskCopyValueForEntitlementWithError(
    SecTaskRef task,
    CFStringRef entitlement,
    CFErrorRef *error)
    __attribute__((weak_import));

// ---------------------------------------------------------------------------
//  Forward declarations for the real (rebound) function pointers
// ---------------------------------------------------------------------------

typedef CFTypeRef (*SecTaskCopyValueForEntitlement_t)(
    SecTaskRef task,
    CFStringRef entitlement,
    CFErrorRef *optionalErr);

typedef CFTypeRef (*SecTaskCopyValueForEntitlementWithError_t)(
    SecTaskRef task,
    CFStringRef entitlement,
    CFErrorRef *error);

static SecTaskCopyValueForEntitlement_t g_origSecTaskCopyValueForEntitlement = NULL;
static SecTaskCopyValueForEntitlementWithError_t g_origSecTaskCopyValueForEntitlementWithError = NULL;

// ---------------------------------------------------------------------------
//  Blocklist
// ---------------------------------------------------------------------------

// List of entitlement prefixes/names that must be hidden from WeChat.
static const char *const kBlockedEntitlements[] = {
    "com.apple.developer.siri",
    // Add any other entitlements missing from the signing cert here, e.g.:
    // "com.apple.developer.homekit",
    // "com.apple.developer.networking.networkextension",
};

static const size_t kBlockedEntitlementsCount =
    sizeof(kBlockedEntitlements) / sizeof(kBlockedEntitlements[0]);

// ---------------------------------------------------------------------------
//  Helpers
// ---------------------------------------------------------------------------

// Returns true when the given CFString matches (fully) any blocked entitlement.
static bool isBlockedEntitlement(CFStringRef entitlement) {
    if (entitlement == NULL) {
        return false;
    }
    // Convert the queried entitlement to a C string once.
    CFIndex length = CFStringGetLength(entitlement);
    if (length == 0 || length > 1024) {
        return false;
    }
    char buffer[2048];
    if (!CFStringGetCString(entitlement, buffer, sizeof(buffer), kCFStringEncodingUTF8)) {
        return false;
    }
    for (size_t i = 0; i < kBlockedEntitlementsCount; i++) {
        if (strcmp(buffer, kBlockedEntitlements[i]) == 0) {
            return true;
        }
    }
    return false;
}

// ---------------------------------------------------------------------------
//  Replacement implementations
// ---------------------------------------------------------------------------

// The modern API (macOS 12+ / iOS 15+).
CFTypeRef mySecTaskCopyValueForEntitlementWithError(
    SecTaskRef task,
    CFStringRef entitlement,
    CFErrorRef *error) {
    if (isBlockedEntitlement(entitlement)) {
        // Pretend the entitlement simply does not exist.
        if (error != NULL) {
            *error = NULL;
        }
        return NULL;
    }
    if (g_origSecTaskCopyValueForEntitlementWithError != NULL) {
        return g_origSecTaskCopyValueForEntitlementWithError(task, entitlement, error);
    }
    return NULL;
}

// The legacy API (still used by many binaries, incl. older WeChat builds).
CFTypeRef mySecTaskCopyValueForEntitlement(
    SecTaskRef task,
    CFStringRef entitlement,
    CFErrorRef *optionalErr) {
    if (isBlockedEntitlement(entitlement)) {
        if (optionalErr != NULL) {
            *optionalErr = NULL;
        }
        return NULL;
    }
    if (g_origSecTaskCopyValueForEntitlement != NULL) {
        return g_origSecTaskCopyValueForEntitlement(task, entitlement, optionalErr);
    }
    return NULL;
}

// ---------------------------------------------------------------------------
//  Constructor
// ---------------------------------------------------------------------------

// Runs automatically when the dylib is loaded into the process.
__attribute__((constructor))
static void BlockIntents_init(void) {
    struct rebinding rebindings[] = {
        {
            "SecTaskCopyValueForEntitlementWithError",
            (void *)mySecTaskCopyValueForEntitlementWithError,
            (void **)&g_origSecTaskCopyValueForEntitlementWithError,
        },
        {
            "SecTaskCopyValueForEntitlement",
            (void *)mySecTaskCopyValueForEntitlement,
            (void **)&g_origSecTaskCopyValueForEntitlement,
        },
    };
    int res = rebind_symbols(rebindings, sizeof(rebindings) / sizeof(rebindings[0]));
    // res < 0 only on allocation failure; nothing sensible to do about it here.
    (void)res;
}
