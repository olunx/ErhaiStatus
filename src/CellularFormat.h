// SPDX-License-Identifier: BSD-2-Clause-Patent
// The cellular modem's values as the panel words them, without AppKit, so the host tests can check them.
//
// A device's kernel driver gives the values as sysctls named by the profile's `cellular` section. Their meaning is that of
// the Surface Pro 12-inch port's driver (olunx/UniXNU-surface-pro-12in-2nd, package/yoga-usb/surface_cell_ctl.c), the first
// to offer them:
//   state      bits 0-3 where the modem is registered (1 the home network, 2 roaming, else not registered), bit 4 a data
//              connection is up, bits 8-15 the signal as the modem reports it (0 to 31; more than 31: not known), bits 16-19
//              the generation of the connection (2 to 5; 0, also from a kernel that does not give it: not known)
//   name       the name of the network the modem is registered with, as the modem gives it; empty when not known
//   operators  the networks the last search found, one a line: number, state (bit 0 the home network, bit 1 not allowed),
//              signal and name, tabs between
//   operator   "auto 52501 0": the mode (auto, manual), the network's number ("-" when not known), the last choice's state
//              (1 and 2 under way, 3 taken, 4 refused)
#ifndef ERHAI_CELLULAR_FORMAT_H
#define ERHAI_CELLULAR_FORMAT_H

#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef enum { ErhaiCellNotRegistered = 0, ErhaiCellHome, ErhaiCellRoaming } ErhaiCellPlace;

typedef struct {
    ErhaiCellPlace place;
    bool connected;
    int bars;                 // 0 to 5; -1 when the modem gives no signal figure
    int generation;           // 2 to 5; 0 when not known or not registered
} ErhaiCellState;

// 0 to 5 bars from the modem's 0 to 31; -1 for a figure outside that.
static inline int erhai_cell_bars(int signal) {
    return signal < 0 || signal > 31 ? -1 : (signal * 5 + 15) / 31;
}

static inline ErhaiCellState erhai_cell_state(int32_t state) {
    ErhaiCellState s;
    int registered = state & 15;
    s.place = registered == 1 ? ErhaiCellHome : registered == 2 ? ErhaiCellRoaming : ErhaiCellNotRegistered;
    s.connected = (state & 16) != 0;
    s.bars = erhai_cell_bars((state >> 8) & 255);
    int generation = (state >> 16) & 15;
    s.generation = s.place != ErhaiCellNotRegistered && generation >= 2 && generation <= 5 ? generation : 0;
    return s;
}

// "5G", "4G", "3G", "2G"; NULL for no generation.
static inline const char *erhai_cell_generation(int generation) {
    return generation == 5 ? "5G" : generation == 4 ? "4G" : generation == 3 ? "3G" : generation == 2 ? "2G" : NULL;
}

// A network's number: five or six digits and nothing else. Only such a text, or "auto", is ever given to a driver.
static inline bool erhai_cell_number(const char *text) {
    size_t n = text ? strlen(text) : 0;
    if (n != 5 && n != 6) return false;
    for (size_t i = 0; i < n; ++i) {
        if (text[i] < '0' || text[i] > '9') return false;
    }
    return true;
}

typedef struct {
    char number[8];
    int state;
    int signal;               // as reported; erhai_cell_bars words it
    char name[64];            // shown while the list is open, never stored or logged
} ErhaiCellNetwork;

// One line of `operators`. False for a line that names no network.
static inline bool erhai_cell_network(const char *line, size_t length, ErhaiCellNetwork *out) {
    const char *field[4] = { line, NULL, NULL, NULL };
    size_t size[4] = { 0, 0, 0, 0 };
    unsigned n = 0;
    for (size_t i = 0; i < length; ++i) {
        if (line[i] == '\t' && n < 3) {
            field[++n] = line + i + 1;
        } else {
            size[n]++;
        }
    }
    if (n < 2 || size[0] >= sizeof(out->number)) return false;
    memset(out, 0, sizeof(*out));
    memcpy(out->number, field[0], size[0]);
    if (!erhai_cell_number(out->number)) return false;
    char digits[12] = { 0 };
    memcpy(digits, field[1], size[1] < sizeof(digits) - 1 ? size[1] : sizeof(digits) - 1);
    out->state = atoi(digits);
    memset(digits, 0, sizeof(digits));
    memcpy(digits, field[2], size[2] < sizeof(digits) - 1 ? size[2] : sizeof(digits) - 1);
    out->signal = size[2] ? atoi(digits) : 99;
    if (n == 3) {
        while (size[3] && (field[3][0] == ' ')) { field[3]++; size[3]--; }
        while (size[3] && (field[3][size[3] - 1] == ' ' || field[3][size[3] - 1] == '\r')) size[3]--;
        memcpy(out->name, field[3], size[3] < sizeof(out->name) - 1 ? size[3] : sizeof(out->name) - 1);
    }
    return true;
}

// What the counters have grown by since the last look. A restart begins them at zero again, so with another boot time, or
// a counter that went back, all of the new figure is new.
static inline void erhai_cell_grown(int64_t savedBoot, uint64_t savedRx, uint64_t savedTx, int64_t boot, uint64_t rx,
                                    uint64_t tx, uint64_t *moreRx, uint64_t *moreTx) {
    bool same = boot == savedBoot && rx >= savedRx && tx >= savedTx;
    *moreRx = same ? rx - savedRx : rx;
    *moreTx = same ? tx - savedTx : tx;
}

// The first day of the usage period that `year-month-day` lies in, for a period that begins on `reset` of each month
// (1 to 28; other values are brought into that range).
static inline void erhai_cell_period_start(int year, int month, int day, int reset, int *startYear, int *startMonth,
                                           int *startDay) {
    if (reset < 1) reset = 1;
    if (reset > 28) reset = 28;
    if (day < reset) {
        if (--month < 1) {
            month = 12;
            --year;
        }
    }
    *startYear = year;
    *startMonth = month;
    *startDay = reset;
}

#endif
