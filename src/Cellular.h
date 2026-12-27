// SPDX-License-Identifier: BSD-2-Clause-Patent
// The cellular modem of a device whose kernel driver offers its values as sysctls (the profile's `cellular` section):
// where it is registered, how much data went over it today and in this period, and the choice of the network. The two
// switches (mobile data, data when roaming) are quick controls of the kind sysctl-toggle. What a device's kernel does
// when asked (the profile's `actions`) is here too, since both end in the More menu.
#import <AppKit/AppKit.h>
#import "Profile.h"

NS_ASSUME_NONNULL_BEGIN

@interface ErhaiCellular : NSObject

- (instancetype)initWithSpec:(nullable ErhaiCellularSpec *)spec actions:(NSArray<ErhaiActionSpec *> *)actions;

// Reads the counters and adds what they have grown by to today's usage. Cheap; called with every sample of the network.
- (void)sample;

// "Home network · connected · signal 4/5" (the More menu's line and the network card's detail row), or nil while the
// kernel has no modem values in this start. The network's name is in the panel's heading (titleText), not here.
@property (nonatomic, readonly, copy, nullable) NSString *statusText;
// "Carrier 5G", the heading above the panel's quick controls: the name of the network it is registered with and the
// generation of the connection; nil when not registered or when the kernel gives neither.
@property (nonatomic, readonly, copy, nullable) NSString *titleText;
// "connected · signal 4/5" ("roaming · …" when roaming, "not registered"): what the panel shows beside the title; nil
// while the kernel has no modem values in this start.
@property (nonatomic, readonly, copy, nullable) NSString *detailText;
// "today 120 MB · period 3.2 GB", or nil without counters.
@property (nonatomic, readonly, copy, nullable) NSString *usageText;

// The items for the More menu as things stand now: the network choice, the day a period begins, the actions on offer.
// Empty when there is nothing to offer. The names of the networks found are in the items' titles and nowhere else.
- (NSArray<NSMenuItem *> *)menuItems;

@end

NS_ASSUME_NONNULL_END
