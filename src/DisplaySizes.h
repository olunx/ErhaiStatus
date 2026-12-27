// SPDX-License-Identifier: BSD-2-Clause-Patent
// "Display Size" in the More menu, for a device whose profile has a `display_sizes` section: the sharp sizes of the built-in
// panel, switched with the system's own display calls, so that macOS remembers the choice. A new size is tried first and kept
// only when confirmed within fifteen seconds.
#import <AppKit/AppKit.h>
#import "Profile.h"

NS_ASSUME_NONNULL_BEGIN

@interface ErhaiDisplaySizes : NSObject
- (instancetype)initWithSpec:(ErhaiDisplaySizesSpec *)spec;
// The menu item with the sizes as they are now, the current one ticked.
- (NSMenuItem *)menuItem;
@end

NS_ASSUME_NONNULL_END
