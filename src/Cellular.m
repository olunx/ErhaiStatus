// SPDX-License-Identifier: BSD-2-Clause-Patent
// After the Surface Pro 12-inch port's own menu bar tool (olunx/UniXNU-surface-pro-12in-2nd, package/cell-menu, MIT and
// BSD-2-Clause-Patent, by the same owner), which this replaces there: the same values, the same bookkeeping and the same
// care with what is kept. Usage is bytes a day in ~/Library/Application Support/ErhaiStatus/cellular-usage.json and
// nothing else. No number of the device or of the SIM and no address is read, shown or stored. The names of the networks
// (the one it is registered with, those a search found) are shown in the panel and the menu and kept in memory for that;
// only a network's number, checked to be five or six digits, or the word auto is given to the driver or written down.
#import "Cellular.h"
#import "CellularFormat.h"
#import "StatusFormat.h"
#include <sys/sysctl.h>
#include <sys/time.h>

static BOOL readInt(NSString *name, int *value) {
    size_t size = sizeof(*value);
    return name && sysctlbyname(name.UTF8String, value, &size, NULL, 0) == 0 && size == sizeof(*value);
}

static BOOL readQuad(NSString *name, uint64_t *value) {
    size_t size = sizeof(*value);
    return name && sysctlbyname(name.UTF8String, value, &size, NULL, 0) == 0 && size == sizeof(*value);
}

static NSString *readText(NSString *name) {
    char buffer[2049] = { 0 };
    size_t size = sizeof(buffer) - 1;
    if (!name || sysctlbyname(name.UTF8String, buffer, &size, NULL, 0) != 0) return nil;
    return [NSString stringWithUTF8String:buffer];
}

static BOOL writeInt(NSString *name, int value) {
    return name && sysctlbyname(name.UTF8String, NULL, NULL, &value, sizeof(value)) == 0;
}

static int64_t bootSecond(void) {
    struct timeval boot = { 0, 0 };
    size_t size = sizeof(boot);
    return sysctlbyname("kern.boottime", &boot, &size, NULL, 0) == 0 ? (int64_t)boot.tv_sec : 0;
}

static NSString *dayKey(NSInteger year, NSInteger month, NSInteger day) {
    return [NSString stringWithFormat:@"%04ld-%02ld-%02ld", (long)year, (long)month, (long)day];
}

static void tell(NSString *title, NSString *text) {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = title;
    alert.informativeText = text;
    [NSApp activateIgnoringOtherApps:YES];
    [alert runModal];
}

@implementation ErhaiCellular {
    ErhaiCellularSpec *_spec;
    NSArray<ErhaiActionSpec *> *_actions;
    NSURL *_file;
    // The usage file: the start the counters belong to, the counters when last looked at, bytes a day, the reset day.
    int64_t _boot;
    uint64_t _received, _sent;
    NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *_days;
    NSInteger _resetDay;
    // The networks of the last search, as the open menu lists them: their numbers, and their names for the messages.
    NSArray<NSString *> *_found;
    NSArray<NSString *> *_foundNames;
}

- (instancetype)initWithSpec:(ErhaiCellularSpec *)spec actions:(NSArray<ErhaiActionSpec *> *)actions {
    self = [super init];
    if (!self) return nil;
    _spec = spec;
    _actions = [actions copy];
    _days = [NSMutableDictionary dictionary];
    _resetDay = 1;
    _found = @[];
    _foundNames = @[];
    if (spec.rxSysctl && spec.txSysctl) {
        NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
        NSURL *folder = [support URLByAppendingPathComponent:@"ErhaiStatus" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:NULL];
        _file = [folder URLByAppendingPathComponent:@"cellular-usage.json"];
        if (spec.importUsage && ![NSFileManager.defaultManager fileExistsAtPath:_file.path]) {
            // Once: the days an earlier tool counted. Its file is left as it is.
            NSString *earlier = spec.importUsage.stringByExpandingTildeInPath;
            [NSFileManager.defaultManager copyItemAtPath:earlier toPath:_file.path error:NULL];
        }
        [self load];
    }
    return self;
}

- (void)load {
    NSData *data = [NSData dataWithContentsOfURL:_file];
    NSDictionary *saved = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    if (![saved isKindOfClass:[NSDictionary class]]) return;
    _boot = [saved[@"boot"] isKindOfClass:[NSNumber class]] ? [saved[@"boot"] longLongValue] : 0;
    _received = [saved[@"received"] isKindOfClass:[NSNumber class]] ? [saved[@"received"] unsignedLongLongValue] : 0;
    _sent = [saved[@"sent"] isKindOfClass:[NSNumber class]] ? [saved[@"sent"] unsignedLongLongValue] : 0;
    NSInteger reset = [saved[@"resetDay"] isKindOfClass:[NSNumber class]] ? [saved[@"resetDay"] integerValue] : 1;
    _resetDay = MIN(MAX(reset, 1), 28);
    NSDictionary *days = [saved[@"days"] isKindOfClass:[NSDictionary class]] ? saved[@"days"] : @{};
    for (id key in days) {
        NSArray *pair = days[key];
        if ([key isKindOfClass:[NSString class]] && [pair isKindOfClass:[NSArray class]] && pair.count == 2 &&
            [pair[0] isKindOfClass:[NSNumber class]] && [pair[1] isKindOfClass:[NSNumber class]]) {
            _days[key] = pair;
        }
    }
}

- (void)save {
    NSDictionary *usage = @{ @"boot": @(_boot), @"received": @(_received), @"sent": @(_sent), @"days": _days, @"resetDay": @(_resetDay) };
    NSData *data = [NSJSONSerialization dataWithJSONObject:usage options:0 error:NULL];
    if (data) [data writeToURL:_file atomically:YES];
}

- (NSString *)today {
    NSDateComponents *parts = [NSCalendar.currentCalendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                                           fromDate:[NSDate date]];
    return dayKey(parts.year, parts.month, parts.day);
}

- (void)sample {
    uint64_t received = 0, sent = 0;
    if (!_file || !readQuad(_spec.rxSysctl, &received) || !readQuad(_spec.txSysctl, &sent)) return;
    int64_t boot = bootSecond();
    uint64_t moreReceived = 0, moreSent = 0;
    erhai_cell_grown(_boot, _received, _sent, boot, received, sent, &moreReceived, &moreSent);
    BOOL moved = boot != _boot || received != _received || sent != _sent;
    _boot = boot;
    _received = received;
    _sent = sent;
    if (moreReceived || moreSent) {
        NSString *today = [self today];
        NSArray<NSNumber *> *day = _days[today] ?: @[@0, @0];
        _days[today] = @[@(day[0].unsignedLongLongValue + moreReceived), @(day[1].unsignedLongLongValue + moreSent)];
        if (_days.count > 400) {                                    // about a year is kept
            NSArray<NSString *> *sorted = [_days.allKeys sortedArrayUsingSelector:@selector(compare:)];
            for (NSUInteger i = 0; i < sorted.count - 400; ++i) [_days removeObjectForKey:sorted[i]];
        }
    }
    if (moved) [self save];
}

- (uint64_t)bytesToday {
    NSArray<NSNumber *> *day = _days[[self today]];
    return day ? day[0].unsignedLongLongValue + day[1].unsignedLongLongValue : 0;
}

// From the last reset day up to now.
- (uint64_t)bytesThisPeriod {
    NSDateComponents *parts = [NSCalendar.currentCalendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                                           fromDate:[NSDate date]];
    int year = 0, month = 0, day = 0;
    erhai_cell_period_start((int)parts.year, (int)parts.month, (int)parts.day, (int)_resetDay, &year, &month, &day);
    NSString *first = dayKey(year, month, day);
    uint64_t total = 0;
    for (NSString *key in _days) {
        if ([key compare:first] == NSOrderedAscending) continue;
        total += _days[key][0].unsignedLongLongValue + _days[key][1].unsignedLongLongValue;
    }
    return total;
}

// The name of the network the modem is registered with, as the modem gives it; nil when it gives none.
- (NSString *)networkName {
    NSString *name = [readText(_spec.nameSysctl) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return name.length ? name : nil;
}

// "Carrier 5G": the network's name and the generation of the connection, either alone where the other is not known.
- (NSString *)titleText {
    int state = 0;
    if (!_spec || !readInt(_spec.stateSysctl, &state)) return nil;
    ErhaiCellState s = erhai_cell_state(state);
    if (s.place == ErhaiCellNotRegistered) return nil;
    const char *generation = erhai_cell_generation(s.generation);
    NSString *name = [self networkName];
    if (name && generation) return [NSString stringWithFormat:@"%@ %s", name, generation];
    return name ?: (generation ? @(generation) : nil);
}

- (NSString *)statusText {
    int state = 0;
    if (!_spec || !readInt(_spec.stateSysctl, &state)) return nil;
    ErhaiCellState s = erhai_cell_state(state);
    NSString *place = L(s.place == ErhaiCellHome ? @"cell.place.home" : s.place == ErhaiCellRoaming ? @"cell.place.roaming" : @"cell.place.none");
    NSString *link = L(s.connected ? @"cell.connected" : @"cell.disconnected");
    NSString *bars = s.bars < 0 ? L(@"cell.signal.unknown") : [NSString stringWithFormat:L(@"cell.signal.bars"), s.bars];
    // With the network named, "home network" says nothing more; roaming is still said.
    NSString *title = self.titleText;
    if (!title) return [NSString stringWithFormat:@"%@ · %@ · %@", place, link, bars];
    return [NSString stringWithFormat:@"%@ · %@", title, self.detailText];
}

// What stands beside the title: "connected · signal 4/5", with "roaming" first when roaming, or "not registered".
- (NSString *)detailText {
    int state = 0;
    if (!_spec || !readInt(_spec.stateSysctl, &state)) return nil;
    ErhaiCellState s = erhai_cell_state(state);
    if (s.place == ErhaiCellNotRegistered) return L(@"cell.place.none");
    NSString *link = L(s.connected ? @"cell.connected" : @"cell.disconnected");
    NSString *bars = s.bars < 0 ? L(@"cell.signal.unknown") : [NSString stringWithFormat:L(@"cell.signal.bars"), s.bars];
    if (s.place == ErhaiCellRoaming) return [NSString stringWithFormat:@"%@ · %@ · %@", L(@"cell.place.roaming"), link, bars];
    return [NSString stringWithFormat:@"%@ · %@", link, bars];
}

- (NSString *)usageText {
    if (!_file) return nil;
    uint64_t received = 0;
    if (_days.count == 0 && !readQuad(_spec.rxSysctl, &received)) return nil;
    return [NSString stringWithFormat:L(@"cell.usage.val"), ErhaiBytes([self bytesToday]), ErhaiBytes([self bytesThisPeriod])];
}

#pragma mark - The More menu

static NSMenuItem *line(NSString *text) {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:text action:NULL keyEquivalent:@""];
    item.enabled = NO;
    return item;
}

- (NSMenuItem *)item:(NSString *)title action:(SEL)action {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:@""];
    item.target = self;
    return item;
}

// The mode ("auto", "manual"), the network's number ("-" when not known) and the last choice's state.
- (void)networkNow:(NSString **)mode number:(NSString **)number choice:(int *)choice {
    NSString *text = readText(_spec.operatorSysctl) ?: @"";
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [text componentsSeparatedByString:@" "]) {
        if (word.length) [words addObject:word];
    }
    *mode = words.count > 0 ? words[0] : @"unknown";
    *number = words.count > 1 ? words[1] : @"-";
    *choice = words.count > 2 ? words[2].intValue : 0;
}

- (NSMenuItem *)operatorsItem {
    int scan = 0;
    if (!_spec.scanSysctl || !_spec.operatorSysctl || !readInt(_spec.scanSysctl, &scan) || scan < 0) return nil;   // no modem in this start
    NSString *mode = nil, *number = nil;
    int choice = 0;
    [self networkNow:&mode number:&number choice:&choice];
    NSMenu *list = [[NSMenu alloc] initWithTitle:@""];
    list.autoenablesItems = NO;
    NSString *head = L([mode isEqualToString:@"manual"] ? @"cell.op.manual" : [mode isEqualToString:@"auto"] ? @"cell.op.auto" : @"cell.op.unknown");
    // The network by its name; by its number only when the modem gives no name.
    NSString *now = [self networkName] ?: (erhai_cell_number(number.UTF8String) ? number : nil);
    if (now) head = [NSString stringWithFormat:L(@"cell.op.now"), head, now];
    [list addItem:line(head)];
    if (choice == 1 || choice == 2) [list addItem:line(L(@"cell.op.switching"))];
    if (choice == 4) [list addItem:line(L(@"cell.op.refused"))];
    [list addItem:[NSMenuItem separatorItem]];
    NSMenuItem *automatic = [self item:L(@"cell.op.chooseAuto") action:@selector(chooseAutomatic:)];
    automatic.state = [mode isEqualToString:@"auto"] ? NSControlStateValueOn : NSControlStateValueOff;
    [list addItem:automatic];
    BOOL looking = scan == 1 || scan == 2;
    NSMenuItem *search = [self item:L(looking ? @"cell.op.searching" : @"cell.op.search") action:@selector(searchNetworks:)];
    search.enabled = !looking;
    [list addItem:search];
    if (scan == 4) [list addItem:line(L(@"cell.op.searchFailed"))];
    if (scan == 3) {
        NSMutableArray<NSString *> *found = [NSMutableArray array], *foundNames = [NSMutableArray array];
        [list addItem:[NSMenuItem separatorItem]];
        NSString *rows = readText(_spec.operatorsSysctl) ?: @"";
        NSArray<NSString *> *lines = [rows componentsSeparatedByString:@"\n"];
        // A network is listed by its name. Its number is added only where the name alone would not tell it from another
        // in the list, and stands alone where the modem gives no name.
        NSCountedSet<NSString *> *names = [NSCountedSet set];
        for (NSString *row in lines) {
            const char *text = row.UTF8String;
            ErhaiCellNetwork network;
            if (!text || !erhai_cell_network(text, strlen(text), &network)) continue;
            NSString *name = [NSString stringWithUTF8String:network.name];
            if (name.length) [names addObject:name];
        }
        for (NSString *row in lines) {
            const char *text = row.UTF8String;
            ErhaiCellNetwork network;
            if (!text || !erhai_cell_network(text, strlen(text), &network)) continue;
            NSString *identifier = @(network.number);
            NSString *name = [NSString stringWithUTF8String:network.name] ?: @"";
            NSString *title = !name.length ? identifier
                : [names countForObject:name] > 1 ? [NSString stringWithFormat:@"%@ (%@)", name, identifier] : name;
            [foundNames addObject:title];
            int bars = erhai_cell_bars(network.signal);
            if (bars >= 0) title = [title stringByAppendingFormat:@" · %@", [NSString stringWithFormat:L(@"cell.signal.bars"), bars]];
            if (network.state & 1) title = [title stringByAppendingFormat:@" · %@", L(@"cell.op.home")];
            if (network.state & 2) title = [title stringByAppendingFormat:@" · %@", L(@"cell.op.forbidden")];
            NSMenuItem *entry = [self item:title action:@selector(chooseNetwork:)];
            entry.tag = (NSInteger)found.count;
            entry.state = [mode isEqualToString:@"manual"] && [identifier isEqualToString:number] ? NSControlStateValueOn : NSControlStateValueOff;
            [list addItem:entry];
            [found addObject:identifier];
        }
        if (found.count == 0) [list addItem:line(L(@"cell.op.none"))];
        _found = found;
        _foundNames = foundNames;
    }
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:L(@"cell.op.title") action:NULL keyEquivalent:@""];
    item.submenu = list;
    return item;
}

- (NSArray<NSMenuItem *> *)menuItems {
    NSMutableArray<NSMenuItem *> *items = [NSMutableArray array];
    NSString *status = self.statusText;
    if (status) {
        [items addObject:line([NSString stringWithFormat:L(@"cell.menu.status"), status])];
        NSMenuItem *operators = [self operatorsItem];
        if (operators) [items addObject:operators];
    }
    if (_file && (status || _days.count)) {
        NSMenu *days = [[NSMenu alloc] initWithTitle:@""];
        for (NSInteger day = 1; day <= 28; ++day) {
            NSMenuItem *entry = [self item:[NSString stringWithFormat:L(@"cell.reset.day"), (int)day] action:@selector(chooseDay:)];
            entry.tag = day;
            entry.state = day == _resetDay ? NSControlStateValueOn : NSControlStateValueOff;
            [days addItem:entry];
        }
        NSMenuItem *dayItem = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:L(@"cell.reset.title"), (int)_resetDay]
                                                         action:NULL keyEquivalent:@""];
        dayItem.submenu = days;
        [items addObject:dayItem];
    }
    for (NSUInteger i = 0; i < _actions.count; ++i) {
        ErhaiActionSpec *action = _actions[i];
        int present = 0, now = 0;
        if (action.presentSysctl && (!readInt(action.presentSysctl, &present) || present != 1)) continue;
        if (!readInt(action.sysctlName, &now)) continue;            // a kernel without it
        NSMenuItem *entry = [self item:action.label action:@selector(runAction:)];
        entry.tag = (NSInteger)i;
        [items addObject:entry];
    }
    return items;
}

- (void)chooseDay:(NSMenuItem *)sender {
    _resetDay = MIN(MAX(sender.tag, 1), 28);
    [self save];
}

- (void)searchNetworks:(NSMenuItem *)sender {
    (void)sender;
    if (!writeInt(_spec.scanSysctl, 1)) {
        tell(L(@"cell.op.searchNotStarted"), L(@"cell.notReady"));
        return;
    }
    __weak typeof(self) weakSelf = self;
    NSTimer *watch = [NSTimer timerWithTimeInterval:5.0 repeats:YES block:^(NSTimer *timer) {
        typeof(self) strongSelf = weakSelf;
        int state = -1;
        if (strongSelf && readInt(strongSelf->_spec.scanSysctl, &state) && (state == 1 || state == 2)) return;
        [timer invalidate];
        if (state == 3) tell(L(@"cell.op.searchDone"), L(@"cell.op.searchDoneText"));
        else tell(L(@"cell.op.searchFailedTitle"), L(@"cell.op.searchFailedText"));
    }];
    [NSRunLoop.mainRunLoop addTimer:watch forMode:NSRunLoopCommonModes];
}

// value: "auto" or a network's number, checked here. The kernel's value now and the note for the next start.
- (void)setNetwork:(NSString *)value {
    if (![value isEqualToString:@"auto"] && !erhai_cell_number(value.UTF8String)) return;
    const char *text = value.UTF8String;
    if (!_spec.operatorSysctl || sysctlbyname(_spec.operatorSysctl.UTF8String, NULL, NULL, (void *)text, strlen(text)) != 0) {
        tell(L(@"cell.op.notSwitched"), L(@"cell.op.notSwitchedBusy"));
        return;
    }
    if (_spec.saveDomain) {
        CFStringRef domain = (__bridge CFStringRef)_spec.saveDomain;
        CFPreferencesSetAppValue(CFSTR("operator"), (__bridge CFStringRef)value, domain);
        CFPreferencesAppSynchronize(domain);
    }
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:150.0];   // the modem has two minutes for it
    __weak typeof(self) weakSelf = self;
    NSTimer *watch = [NSTimer timerWithTimeInterval:5.0 repeats:YES block:^(NSTimer *timer) {
        typeof(self) strongSelf = weakSelf;
        NSString *mode = nil, *number = nil;
        int choice = 0;
        if (strongSelf) [strongSelf networkNow:&mode number:&number choice:&choice];
        if (strongSelf && (choice == 1 || choice == 2) && [until timeIntervalSinceNow] > 0) return;
        [timer invalidate];
        if (choice == 3) {
            tell(L(@"cell.op.switched"), [value isEqualToString:@"auto"] ? L(@"cell.op.switchedAuto")
                                                                       : [NSString stringWithFormat:L(@"cell.op.switchedManual"), [strongSelf nameOfFound:value] ?: value]);
        } else {
            tell(L(@"cell.op.notSwitched"), L(@"cell.op.notSwitchedRefused"));
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:watch forMode:NSRunLoopCommonModes];
}

// What the list called the network with this number; the number where the list no longer has it.
- (NSString *)nameOfFound:(NSString *)number {
    NSUInteger at = [_found indexOfObject:number];
    return at != NSNotFound && at < _foundNames.count ? _foundNames[at] : number;
}

- (void)chooseAutomatic:(NSMenuItem *)sender {
    (void)sender;
    [self setNetwork:@"auto"];
}

- (void)chooseNetwork:(NSMenuItem *)sender {
    if (sender.tag < 0 || (NSUInteger)sender.tag >= _found.count) return;
    [self setNetwork:_found[(NSUInteger)sender.tag]];
}

#pragma mark - Actions

- (void)follow:(ErhaiActionSpec *)action left:(int)left {
    int state = 0;
    BOOL read = readInt(action.sysctlName, &state);
    if (read && state == action.busyValue && left > 0) {
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf follow:action left:left - 1];
        });
        return;
    }
    NSArray<NSString *> *result = read ? action.results[[NSString stringWithFormat:@"%d", state]] : nil;
    if (!result) result = action.results[@"default"];
    if (result) tell(result[0], result[1]);
}

- (void)runAction:(NSMenuItem *)sender {
    if (sender.tag < 0 || (NSUInteger)sender.tag >= _actions.count) return;
    ErhaiActionSpec *action = _actions[(NSUInteger)sender.tag];
    if (!writeInt(action.sysctlName, action.value)) {
        tell(L(@"action.notStarted"), L(@"action.notStartedText"));
        return;
    }
    [self follow:action left:120];                                  // twice a second, for a minute at most
}

@end
