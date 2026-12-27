// SPDX-License-Identifier: BSD-2-Clause-Patent
// The device profile: an optional JSON5 file, parsed once at launch, that adds device names, data sources,
// controls and a boot switch to what every Mac has.
#import <Foundation/Foundation.h>
#import "Registry.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, ErhaiNetLinkKind) {
    ErhaiNetLinkNone = 0,
    ErhaiNetLinkWiFi,
    ErhaiNetLinkEthernet,
    ErhaiNetLinkUSB,
    ErhaiNetLinkCellular,
};

// A number or string from a sysctl, an IORegistry property or a literal. An IORegistry key may name nested dictionary
// members with "/" and may hold "{i}", which expands to every index from 0 that the service has.
@interface ErhaiSource : NSObject
- (NSUInteger)count;
- (BOOL)read:(double *)value;
- (BOOL)read:(double *)value at:(NSUInteger)index;
- (nullable NSString *)string;
@end

@interface ErhaiControlSpec : NSObject
@property (nonatomic, readonly, copy) NSString *identifier;
@property (nonatomic, readonly, copy) NSString *label;
@property (nonatomic, readonly, copy) NSString *symbol;
// preference-toggle: a boolean preference.
@property (nonatomic, readonly, copy) NSString *domain;
@property (nonatomic, readonly, copy) NSString *key;
@property (nonatomic, readonly) BOOL invert;
@property (nonatomic, readonly, copy, nullable) NSString *notify;
// iokit-level: a level a driver keeps, 0 for off. levels is empty for the other kind.
@property (nonatomic, readonly) ErhaiService *service;
@property (nonatomic, readonly, copy) NSString *setKey;
@property (nonatomic, readonly, copy) NSString *levelKey;
@property (nonatomic, readonly, copy) NSArray<NSNumber *> *levels;
// sysctl-toggle: an integer the kernel keeps, 0 for off; with a save domain the choice is also written there as an
// integer under the save key, for whatever sets it again at the next start.
@property (nonatomic, readonly, copy, nullable) NSString *sysctlName;
@property (nonatomic, readonly, copy, nullable) NSString *saveDomain;
@property (nonatomic, readonly, copy, nullable) NSString *saveKey;
@end

@interface ErhaiBootTarget : NSObject
@property (nonatomic, readonly, copy) NSString *identifier;
@property (nonatomic, readonly, copy) NSString *label;
@property (nonatomic, readonly, copy, nullable) NSString *presentKey;
@property (nonatomic, readonly, copy) NSString *symbol;
// NO for a target that only names a pending request made elsewhere, such as the boot menu.
@property (nonatomic, readonly) BOOL button;
// Set for the target whose restart begins an update of the platform: what the user does after it.
@property (nonatomic, readonly, copy, nullable) NSString *updateHint;
@end

@interface ErhaiBootSwitchSpec : NSObject
// Either the IOKit service with its request and pending properties, or one integer sysctl that takes the target's id as a
// number and reads back the pending one (the cancel value when none is pending).
@property (nonatomic, readonly, nullable) ErhaiService *service;
@property (nonatomic, readonly, copy, nullable) NSString *sysctlName;
@property (nonatomic, readonly, copy) NSString *requestKey;
@property (nonatomic, readonly, copy) NSString *pendingKey;
@property (nonatomic, readonly, copy) NSString *cancelValue;
@property (nonatomic, readonly, copy) NSArray<ErhaiBootTarget *> *targets;
@end

// The cellular modem's sysctls (CellularFormat.h says what they hold). Only `state` is required.
@interface ErhaiCellularSpec : NSObject
@property (nonatomic, readonly, copy) NSString *stateSysctl;
@property (nonatomic, readonly, copy, nullable) NSString *rxSysctl;
@property (nonatomic, readonly, copy, nullable) NSString *txSysctl;
@property (nonatomic, readonly, copy, nullable) NSString *scanSysctl;
@property (nonatomic, readonly, copy, nullable) NSString *operatorsSysctl;
@property (nonatomic, readonly, copy, nullable) NSString *operatorSysctl;
@property (nonatomic, readonly, copy, nullable) NSString *nameSysctl;
// Where a chosen network is written down (key "operator") for the next start.
@property (nonatomic, readonly, copy, nullable) NSString *saveDomain;
// A usage file of the same form kept by an earlier tool (a path, ~ for the home folder): taken over once, when this
// app has none of its own yet.
@property (nonatomic, readonly, copy, nullable) NSString *importUsage;
@end

// "Display Size" in the More menu: the built-in panel's sharp sizes.
@interface ErhaiDisplaySizesSpec : NSObject
// The panel's own width in pixels: its size at one pixel a point is listed too, and sizes are named by their scale. 0: not known.
@property (nonatomic, readonly) int nativeWidth;
// The scale to mark as recommended, in percent; 0 for none.
@property (nonatomic, readonly) int recommendedPercent;
// An integer sysctl the display driver is told the pixels across in, after every change.
@property (nonatomic, readonly, copy, nullable) NSString *drawsSysctl;
@end

// Something the device's kernel does when asked: an integer written to a sysctl, which then reads as `busy` until it is
// done and as its result after that.
@interface ErhaiActionSpec : NSObject
@property (nonatomic, readonly, copy) NSString *identifier;
@property (nonatomic, readonly, copy) NSString *label;
@property (nonatomic, readonly, copy) NSString *sysctlName;
@property (nonatomic, readonly) int value;
// The action is offered only while this sysctl reads 1.
@property (nonatomic, readonly, copy, nullable) NSString *presentSysctl;
@property (nonatomic, readonly) int busyValue;
// Result (as a decimal string, or "default") -> @[title, text].
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSArray<NSString *> *> *results;
@end

// Hardware slots, named by what the panel shows. Frequencies are in MHz, temperatures in °C, limits and brightness in %.
extern NSString *const kErhaiSlotClusterFreq;
extern NSString *const kErhaiSlotClusterMaxFreq;
extern NSString *const kErhaiSlotClusterLimitFreq;
extern NSString *const kErhaiSlotCpuTemp;
extern NSString *const kErhaiSlotCpuSpeedLimit;
extern NSString *const kErhaiSlotGpuName;
extern NSString *const kErhaiSlotGpuMaxFreq;
extern NSString *const kErhaiSlotGpuLimitFreq;
extern NSString *const kErhaiSlotGpuIrq;
extern NSString *const kErhaiSlotGpuTemp;
extern NSString *const kErhaiSlotSkinTemp;
extern NSString *const kErhaiSlotRefreshRate;
extern NSString *const kErhaiSlotBrightness;

@interface ErhaiProfile : NSObject

// -ProfilePath alone if given; otherwise ~/Library/Application Support/ErhaiStatus/profile.json5, then the same under
// /Library.
+ (instancetype)load;

@property (nonatomic, readonly, copy, nullable) NSString *path;
@property (nonatomic, readonly, copy, nullable) NSString *deviceSymbol;
// device.name: the name in the panel's header, in place of the product name the machine itself reports.
@property (nonatomic, readonly, copy, nullable) NSString *deviceName;
// hardware.power: false. The port has no power readings this app can use: no power card, no power item in the menu bar
// and no settings for either.
@property (nonatomic, readonly) BOOL withoutPower;

// The platform is a GitHub repository, "owner/name": its name, author and page follow from it.
@property (nonatomic, readonly, copy, nullable) NSString *platformGithub;
@property (nonatomic, readonly, copy, nullable) NSString *platformName;
@property (nonatomic, readonly, copy, nullable) NSString *platformAuthor;
@property (nonatomic, readonly, copy, nullable) NSURL *platformURL;
// The installed release, from VERSION in the platform's directory: the version, then key=value lines such as commit=.
@property (nonatomic, readonly, copy, nullable) NSString *platformVersion;
@property (nonatomic, readonly, copy, nullable) NSString *platformCommit;
@property (nonatomic, readonly, copy, nullable) NSURL *noticesURL;
@property (nonatomic, readonly, copy, nullable) NSURL *upgradeURL;
@property (nonatomic, readonly) BOOL managesApp;

@property (nonatomic, readonly, copy) NSArray<NSString *> *clusterNames;
// IOKit class of a network controller -> its ErhaiNetLinkKind.
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSNumber *> *networkClasses;
// A registry property of a network controller (or of a service above it) that names its kind: "wifi", "ethernet", "usb"
// or "cellular". For a driver whose one controller class serves several kinds of network. Looked at before the classes.
@property (nonatomic, readonly, copy, nullable) NSString *networkKindProperty;
// The kind such a property's value names; nil for any other value.
- (nullable NSNumber *)networkKindNamed:(nullable id)value;
@property (nonatomic, readonly, copy, nullable) NSString *fastChargeMarker;
@property (nonatomic, readonly, copy) NSArray<ErhaiControlSpec *> *controls;
@property (nonatomic, readonly, nullable) ErhaiBootSwitchSpec *bootSwitch;
@property (nonatomic, readonly, nullable) ErhaiCellularSpec *cellular;
@property (nonatomic, readonly, copy) NSArray<ErhaiActionSpec *> *actions;
@property (nonatomic, readonly, nullable) ErhaiDisplaySizesSpec *displaySizes;
@property (nonatomic, readonly, copy) NSDictionary<NSString *, id> *defaultPrefs;

- (nullable ErhaiSource *)source:(NSString *)slot;

@end

// A value, or a dictionary of values by language: the one for the app's language, with "en" as the fallback.
id _Nullable ErhaiLocalized(id _Nullable value);

NS_ASSUME_NONNULL_END
