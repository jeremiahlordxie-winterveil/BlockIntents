//
//  BlockIntents.m
//  LiveContainer injection tweak
//
//  Purpose:  Stop WeChat (and similar apps) from crashing when they use SiriKit
//            classes inside LiveContainer.
//
//  Why this works:  Personal / free developer certificates do not carry the
//            `com.apple.developer.siri` entitlement.  iOS's Intents framework
//            throws an Objective-C exception the moment an app actually uses a
//            SiriKit class such as `INPreferences` or `INVocabulary`, because
//            its internal code asserts that entitlement at class-use time
//            (NOT via SecTaskCopyValueForEntitlement, so a lower-level hook of
//            that SPI does not help — see v1).
//
//  Strategy:  Method Swizzling.  We replace the class methods / initialisers
//            that WeChat is known to call with safe stub implementations that
//            return nil / inert objects, so the real SiriKit entitlement check
//            inside Intents is never reached and no exception is thrown.
//
//            The stub classes are injected ephemerally at runtime, so the
//            compiler never needs to link against the Intents framework.
//
//  Usage:    Build as BlockIntents.dylib and load it into WeChat via
//            LiveContainer's tweak injection mechanism.
//

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// ---------------------------------------------------------------------------
//  Stub implementations (stand-in for the blocked SiriKit classes)
// ---------------------------------------------------------------------------

@interface BIProxy : NSObject
@end

@implementation BIProxy
// Class-method stubs reaching the most common SiriKit entry points.
+ (id)sd_nilObject            { return nil; }
+ (id)sd_emptySet             { return [NSSet set]; }
+ (id)sd_emptyArray           { return [NSArray array]; }
+ (NSInteger)sd_zeroInteger   { return 0; }
+ (BOOL)sd_falseBool          { return NO; }
+ (double)sd_zeroDouble       { return 0.0; }

// Instance-method stub: return an inert object so the app's guard against nil
// does not regress into a secondary message-to-nil crash.
- (id)sd_safeInit             { return self; }
- (id)sd_safeValue            { return nil; }
- (NSInteger)sd_safeInteger   { return 0; }
- (BOOL)sd_safeBool           { return NO; }
@end

// ---------------------------------------------------------------------------
//  Swizzle helpers
// ---------------------------------------------------------------------------

static IMP swizzleClassMethod(Class cls, SEL origSel, Class stub, SEL replSel,
                              const char *kind) {
    Method orig = class_getClassMethod(cls, origSel);
    Method repl = class_getClassMethod(stub, replSel);
    if (!orig) {
        NSLog(@"[BlockIntents] %@ does not respond to %@%@ — skipped",
              NSStringFromClass(cls), kind, NSStringFromSelector(origSel));
        return NULL;
    }
    if (!repl) {
        NSLog(@"[BlockIntents] stub missing %@%@", kind, NSStringFromSelector(replSel));
        return NULL;
    }
    method_exchangeImplementations(orig, repl);
    NSLog(@"[BlockIntents] swizzled +[%@ %@] -> +[%@ %@]",
          NSStringFromClass(cls), NSStringFromSelector(origSel),
          NSStringFromClass(stub), NSStringFromSelector(replSel));
    return method_getImplementation(orig);
}

static IMP swizzleInstanceMethod(Class cls, SEL origSel, Class stub, SEL replSel) {
    Method orig = class_getInstanceMethod(cls, origSel);
    Method repl = class_getInstanceMethod(stub, replSel);
    if (!orig) {
        NSLog(@"[BlockIntents] %@ does not respond to -[%@] — skipped",
              NSStringFromClass(cls), NSStringFromSelector(origSel));
        return NULL;
    }
    if (!repl) {
        NSLog(@"[BlockIntents] stub missing -[%@]", NSStringFromSelector(replSel));
        return NULL;
    }
    method_exchangeImplementations(orig, repl);
    NSLog(@"[BlockIntents] swizzled -[%@ %@] -> -[%@ %@]",
          NSStringFromClass(cls), NSStringFromSelector(origSel),
          NSStringFromClass(stub), NSStringFromSelector(replSel));
    return method_getImplementation(orig);
}

// ---------------------------------------------------------------------------
//  Constructor — runs when the dylib is injected
// ---------------------------------------------------------------------------

__attribute__((constructor))
static void BlockIntentsInitialize(void) {
    NSLog(@"[BlockIntents] dylib loaded, patching SiriKit classes…");

    Class prefs = objc_getClass("INPreferences");
    Class vocab = objc_getClass("INVocabulary");
    Class stub  = [BIProxy class];

    // --- INPreferences -----------------------------------------------------
    if (prefs) {
        swizzleClassMethod(prefs, @selector(sharedPreferences),
                           stub, @selector(sd_nilObject), "+");
        swizzleClassMethod(prefs, @selector(sharedPreferencesWithError:),
                           stub, @selector(sd_nilObject), "+");
        swizzleClassMethod(prefs, @selector(siriAuthorizationStatus),
                           stub, @selector(sd_falseBool), "+");
        swizzleClassMethod(prefs, @selector(requestSiriAuthorization:),
                           stub, @selector(sd_nilObject), "+");
        // Some builds hit `[[INPreferences alloc] init]` directly.
        swizzleInstanceMethod(prefs, @selector(init), stub, @selector(sd_safeInit));
        swizzleInstanceMethod(prefs, @selector(initWithCoder:), stub, @selector(sd_safeInit));
    } else {
        NSLog(@"[BlockIntents] INPreferences not present.");
    }

    // --- INVocabulary ------------------------------------------------------
    if (vocab) {
        swizzleClassMethod(vocab, @selector(sharedVocabulary),
                           stub, @selector(sd_nilObject), "+");
        swizzleClassMethod(vocab, @selector(initVocabulary),
                           stub, @selector(sd_nilObject), "+");
        // Instance-based paths too.
        swizzleInstanceMethod(vocab, @selector(init),
                              stub, @selector(sd_safeInit));
    } else {
        NSLog(@"[BlockIntents] INVocabulary not present.");
    }

    NSLog(@"[BlockIntents] SiriKit patch complete.");
}
