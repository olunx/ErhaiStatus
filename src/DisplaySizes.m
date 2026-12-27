// SPDX-License-Identifier: BSD-2-Clause-Patent
// After the Surface Pro 12-inch port's menu bar tool (olunx/UniXNU-surface-pro-12in-2nd, package/cell-menu/sizes.swift, by the
// same owner). Sharp means two pixels a point, or the panel's own width at one pixel a point (everything at its smallest), so
// only those modes are listed. After a change the device's display driver is told how many pixels across macOS now draws at,
// when the profile names a sysctl for that: such a driver scales in software and is not always told by macOS itself.
#import "DisplaySizes.h"
#import "StatusFormat.h"
#include <sys/sysctl.h>

@implementation ErhaiDisplaySizes {
    ErhaiDisplaySizesSpec *_spec;
    NSArray *_modes;                                        // CGDisplayModeRef, as the open menu lists them
}

- (instancetype)initWithSpec:(ErhaiDisplaySizesSpec *)spec {
    self = [super init];
    if (!self) return nil;
    _spec = spec;
    _modes = @[];
    return self;
}

// One mode a width, narrowest first.
- (NSArray *)sharpModes {
    NSDictionary *options = @{ (__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES };
    NSArray *all = CFBridgingRelease(CGDisplayCopyAllDisplayModes(CGMainDisplayID(), (__bridge CFDictionaryRef)options));
    NSMutableDictionary<NSNumber *, id> *byWidth = [NSMutableDictionary dictionary];
    for (id entry in all) {
        CGDisplayModeRef mode = (__bridge CGDisplayModeRef)entry;
        if (!CGDisplayModeIsUsableForDesktopGUI(mode)) continue;
        size_t width = CGDisplayModeGetWidth(mode), pixels = CGDisplayModeGetPixelWidth(mode);
        BOOL sharp = pixels == 2 * width || (_spec.nativeWidth > 0 && width == (size_t)_spec.nativeWidth && pixels == width);
        if (sharp && !byWidth[@(width)]) byWidth[@(width)] = entry;
    }
    NSArray<NSNumber *> *widths = [byWidth.allKeys sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray *modes = [NSMutableArray array];
    for (NSNumber *width in widths) [modes addObject:byWidth[width]];
    return modes;
}

- (NSMenuItem *)menuItem {
    _modes = [self sharpModes];
    CGDisplayModeRef current = CGDisplayCopyDisplayMode(CGMainDisplayID());
    NSMenu *list = [[NSMenu alloc] initWithTitle:@""];
    list.autoenablesItems = NO;
    for (NSUInteger i = 0; i < _modes.count; ++i) {
        CGDisplayModeRef mode = (__bridge CGDisplayModeRef)_modes[i];
        size_t width = CGDisplayModeGetWidth(mode), height = CGDisplayModeGetHeight(mode);
        NSString *title = [NSString stringWithFormat:@"%zu × %zu", width, height];
        if (_spec.nativeWidth > 0 && width > 0) {
            // The scale as other systems name it: the panel's own width over this one, when it is a step of 25 percent.
            double percent = 100.0 * (double)_spec.nativeWidth / (double)width;
            double step = 25.0 * (double)(long)(percent / 25.0 + 0.5);
            if (percent - step < 1.0 && step - percent < 1.0) {
                NSString *format = L((int)step == _spec.recommendedPercent ? @"display.sizes.recommended" : @"display.sizes.percent");
                title = [title stringByAppendingString:[NSString stringWithFormat:format, (int)step]];
            }
        }
        NSMenuItem *entry = [[NSMenuItem alloc] initWithTitle:title action:@selector(chooseSize:) keyEquivalent:@""];
        entry.target = self;
        entry.tag = (NSInteger)i;
        BOOL on = current && CGDisplayModeGetWidth(current) == width && CGDisplayModeGetPixelWidth(current) == CGDisplayModeGetPixelWidth(mode);
        entry.state = on ? NSControlStateValueOn : NSControlStateValueOff;
        [list addItem:entry];
    }
    if (current) CGDisplayModeRelease(current);
    if (_modes.count < 2) {
        NSMenuItem *only = [[NSMenuItem alloc] initWithTitle:L(@"display.sizes.only") action:NULL keyEquivalent:@""];
        only.enabled = NO;
        [list addItem:only];
    }
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:L(@"display.sizes.title") action:NULL keyEquivalent:@""];
    item.submenu = list;
    return item;
}

- (BOOL)set:(CGDisplayModeRef)mode keep:(BOOL)keep {
    CGDisplayConfigRef config = NULL;
    if (CGBeginDisplayConfiguration(&config) != kCGErrorSuccess) return NO;
    if (CGConfigureDisplayWithDisplayMode(config, CGMainDisplayID(), mode, NULL) != kCGErrorSuccess) {
        CGCancelDisplayConfiguration(config);
        return NO;
    }
    if (CGCompleteDisplayConfiguration(config, keep ? kCGConfigurePermanently : kCGConfigureForSession) != kCGErrorSuccess) return NO;
    if (_spec.drawsSysctl) {
        int across = (int)CGDisplayModeGetPixelWidth(mode);
        sysctlbyname(_spec.drawsSysctl.UTF8String, NULL, NULL, &across, sizeof(across));
    }
    return YES;
}

- (void)abortQuestion:(NSTimer *)timer {
    (void)timer;
    [NSApp abortModal];
}

- (void)chooseSize:(NSMenuItem *)sender {
    if (sender.tag < 0 || (NSUInteger)sender.tag >= _modes.count) return;
    CGDisplayModeRef wanted = (__bridge CGDisplayModeRef)_modes[(NSUInteger)sender.tag];
    CGDisplayModeRef before = CGDisplayCopyDisplayMode(CGMainDisplayID());
    if (![self set:wanted keep:NO]) {
        NSAlert *failed = [[NSAlert alloc] init];
        failed.messageText = L(@"display.sizes.failed");
        [NSApp activateIgnoringOtherApps:YES];
        [failed runModal];
        if (before) CGDisplayModeRelease(before);
        return;
    }
    // A size that shows nothing undoes itself: without an answer in fifteen seconds the earlier size comes back.
    NSAlert *question = [[NSAlert alloc] init];
    question.messageText = L(@"display.sizes.keep.title");
    question.informativeText = L(@"display.sizes.keep.text");
    [question addButtonWithTitle:L(@"display.sizes.keep.yes")];
    [question addButtonWithTitle:L(@"display.sizes.keep.no")];
    NSTimer *limit = [NSTimer timerWithTimeInterval:15.0 target:self selector:@selector(abortQuestion:) userInfo:nil repeats:NO];
    [NSRunLoop.mainRunLoop addTimer:limit forMode:NSModalPanelRunLoopMode];
    [NSApp activateIgnoringOtherApps:YES];
    NSModalResponse answer = [question runModal];
    [limit invalidate];
    if (answer == NSAlertFirstButtonReturn) {
        [self set:wanted keep:YES];
    } else if (before) {
        [self set:before keep:NO];
    }
    if (before) CGDisplayModeRelease(before);
}

@end
