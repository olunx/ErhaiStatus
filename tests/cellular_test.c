// SPDX-License-Identifier: BSD-2-Clause-Patent
// The cellular values' wording and bookkeeping (src/CellularFormat.h).
#include <assert.h>
#include <stdio.h>
#include "CellularFormat.h"

static bool network(const char *line, ErhaiCellNetwork *out) {
    return erhai_cell_network(line, strlen(line), out);
}

int main(void) {
    // The modem's 0 to 31 as bars; anything else is not known.
    assert(erhai_cell_bars(0) == 0 && erhai_cell_bars(31) == 5 && erhai_cell_bars(16) == 3 && erhai_cell_bars(4) == 1);
    assert(erhai_cell_bars(32) == -1 && erhai_cell_bars(99) == -1 && erhai_cell_bars(-1) == -1);

    ErhaiCellState s = erhai_cell_state(1 | 16 | (25 << 8));
    assert(s.place == ErhaiCellHome && s.connected && s.bars == 4);
    s = erhai_cell_state(2 | (99 << 8));
    assert(s.place == ErhaiCellRoaming && !s.connected && s.bars == -1);
    s = erhai_cell_state(0);
    assert(s.place == ErhaiCellNotRegistered && !s.connected && s.bars == 0);
    assert(erhai_cell_state(5).place == ErhaiCellNotRegistered);
    // The generation: bits 16-19, 2 to 5, and none when not registered or from a kernel that does not give it.
    assert(erhai_cell_state(1 | 16 | (25 << 8)).generation == 0);
    assert(erhai_cell_state(1 | 16 | (25 << 8) | (5 << 16)).generation == 5 && erhai_cell_state(2 | (4 << 16)).generation == 4);
    assert(erhai_cell_state(1 | (5 << 16)).bars == 0 && erhai_cell_state(1 | (5 << 16) | (31 << 8)).bars == 5);
    assert(erhai_cell_state(0 | (5 << 16)).generation == 0 && erhai_cell_state(1 | (1 << 16)).generation == 0 && erhai_cell_state(1 | (9 << 16)).generation == 0);
    assert(!strcmp(erhai_cell_generation(5), "5G") && !strcmp(erhai_cell_generation(4), "4G") && !strcmp(erhai_cell_generation(3), "3G"));
    assert(!strcmp(erhai_cell_generation(2), "2G") && !erhai_cell_generation(0) && !erhai_cell_generation(6));

    // Only five or six digits are a network's number.
    assert(erhai_cell_number("52501") && erhai_cell_number("310260"));
    assert(!erhai_cell_number("5250") && !erhai_cell_number("5250111") && !erhai_cell_number("5250a") &&
           !erhai_cell_number("auto") && !erhai_cell_number("") && !erhai_cell_number(NULL) && !erhai_cell_number("52501 "));

    ErhaiCellNetwork n;
    assert(network("52501\t1\t20\tExample Mobile ", &n));
    assert(!strcmp(n.number, "52501") && n.state == 1 && n.signal == 20 && !strcmp(n.name, "Example Mobile"));
    assert(network("310260\t2\t\t", &n) && n.state == 2 && n.signal == 99 && n.name[0] == 0);
    assert(network("52503\t0\t7", &n) && n.signal == 7 && n.name[0] == 0);
    assert(network("52505\t0\t31\ta\tb", &n) && !strcmp(n.name, "a\tb"));       // a name keeps what follows the third tab
    assert(!network("52501\t1", &n) && !network("", &n) && !network("name\t1\t2\tx", &n) && !network("5250112345\t1\t2", &n));
    char longName[200];
    memset(longName, 'x', sizeof(longName) - 1);
    longName[sizeof(longName) - 1] = 0;
    memcpy(longName, "52501\t0\t1\t", 10);
    assert(network(longName, &n) && strlen(n.name) == sizeof(n.name) - 1);

    // The counters since the last look; a restart or a counter that went back counts whole.
    uint64_t rx, tx;
    erhai_cell_grown(100, 1000, 500, 100, 1500, 700, &rx, &tx);
    assert(rx == 500 && tx == 200);
    erhai_cell_grown(100, 1000, 500, 200, 300, 40, &rx, &tx);
    assert(rx == 300 && tx == 40);
    erhai_cell_grown(100, 1000, 500, 100, 900, 600, &rx, &tx);
    assert(rx == 900 && tx == 600);
    erhai_cell_grown(100, 1000, 500, 100, 1000, 500, &rx, &tx);
    assert(rx == 0 && tx == 0);

    // The period a day lies in.
    int y, m, d;
    erhai_cell_period_start(2026, 12, 27, 1, &y, &m, &d);
    assert(y == 2026 && m == 12 && d == 1);
    erhai_cell_period_start(2026, 12, 27, 28, &y, &m, &d);
    assert(y == 2026 && m == 11 && d == 28);
    erhai_cell_period_start(2027, 1, 5, 15, &y, &m, &d);
    assert(y == 2026 && m == 12 && d == 15);
    erhai_cell_period_start(2027, 1, 15, 15, &y, &m, &d);
    assert(y == 2027 && m == 1 && d == 15);
    erhai_cell_period_start(2027, 3, 3, 40, &y, &m, &d);
    assert(y == 2027 && m == 2 && d == 28);
    erhai_cell_period_start(2027, 3, 3, 0, &y, &m, &d);
    assert(y == 2027 && m == 3 && d == 1);

    printf("cellular_test: passed\n");
    return 0;
}
