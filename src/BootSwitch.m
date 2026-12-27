// SPDX-License-Identifier: BSD-2-Clause-Patent
#import "BootSwitch.h"
#import "StatusFormat.h"
#include <ApplicationServices/ApplicationServices.h>
#include <CoreServices/CoreServices.h>
#include <errno.h>
#include <sys/sysctl.h>

static BOOL readInt(NSString *name, int *value) {
    size_t size = sizeof(*value);
    return sysctlbyname(name.UTF8String, value, &size, NULL, 0) == 0 && size == sizeof(*value);
}

NSArray<ErhaiBootTarget *> *ErhaiBootTargetsPresent(ErhaiBootSwitchSpec *spec) {
    if (spec.sysctlName) {
        // Every target, as long as the kernel has the value at all.
        int value = 0;
        return readInt(spec.sysctlName, &value) ? spec.targets : @[];
    }
    io_service_t svc = spec.service.service;
    if (!svc) return @[];
    NSMutableArray *present = [NSMutableArray array];
    for (ErhaiBootTarget *target in spec.targets) {
        if (!target.presentKey || [ErhaiRegProperty(svc, target.presentKey) isEqual:@YES]) [present addObject:target];
    }
    return present;
}

NSString *ErhaiBootPending(ErhaiBootSwitchSpec *spec) {
    if (spec.sysctlName) {
        int value = 0;
        if (!readInt(spec.sysctlName, &value)) return nil;
        NSString *pending = [NSString stringWithFormat:@"%d", value];
        return [pending isEqualToString:spec.cancelValue] ? nil : pending;
    }
    return ErhaiRegString(ErhaiRegProperty(spec.service.service, spec.pendingKey));
}

static OSStatus sendLoginWindowRestart(void) {
    ProcessSerialNumber psn = { 0, kSystemProcess };
    AEAddressDesc targetDesc;
    OSStatus err = AECreateDesc(typeProcessSerialNumber, &psn, sizeof(psn), &targetDesc);
    if (err != noErr) return err;

    AppleEvent event = { typeNull, NULL };
    err = AECreateAppleEvent(kCoreEventClass, kAERestart, &targetDesc,
                             kAutoGenerateReturnID, kAnyTransactionID, &event);
    AEDisposeDesc(&targetDesc);
    if (err != noErr) return err;

    err = AESendMessage(&event, NULL, kAENoReply, kAEDefaultTimeout);
    AEDisposeDesc(&event);
    return err;
}

BOOL ErhaiBootRequest(ErhaiBootSwitchSpec *spec, NSString *value, BOOL restart, NSString **error) {
    if (spec.sysctlName) {
        int wanted = value.intValue;
        if (sysctlbyname(spec.sysctlName.UTF8String, NULL, NULL, &wanted, sizeof(wanted)) != 0) {
            if (error) *error = [NSString stringWithFormat:L(@"switch.error.rejected"), errno];
            return NO;
        }
    } else {
        io_service_t svc = spec.service.service;
        if (!svc) {
            if (error) *error = [NSString stringWithFormat:L(@"switch.error.unavailable"), spec.service.className];
            return NO;
        }
        kern_return_t kr = IORegistryEntrySetCFProperties(svc, (__bridge CFDictionaryRef)@{ spec.requestKey: value });
        if (kr != KERN_SUCCESS) {
            if (error) *error = [NSString stringWithFormat:L(@"switch.error.rejected"), kr];
            return NO;
        }
    }
    OSStatus err = restart ? sendLoginWindowRestart() : noErr;
    if (err != noErr) {
        if (error) *error = [NSString stringWithFormat:L(@"switch.error.restart"), (int)err];
        return NO;
    }
    return YES;
}
