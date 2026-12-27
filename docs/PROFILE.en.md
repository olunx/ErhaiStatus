<!-- SPDX-License-Identifier: BSD-2-Clause-Patent -->
# Device profiles

[中文](PROFILE.md)

A device profile is an optional JSON5 file that tells ErhaiStatus about one device: readings that macOS's own interfaces do not provide, the device's own switches, buttons that restart into other operating systems, and the device's default settings. Without a profile, ErhaiStatus shows what every Mac has.

A complete example is the profile of the OnePlus Pad 2 Pro: [examples/onepluspad-2pro.json5](examples/onepluspad-2pro.json5). One with a cellular modem is the profile of the Surface Pro 12-inch (5G): [examples/surface-pro-12in-2nd.json5](examples/surface-pro-12in-2nd.json5).

## Where the app looks

The app reads the profile once at launch and takes the first of these that it can read and whose `schema` is 1:

1. The file given with the launch argument `-ProfilePath <path>`. With this argument the app reads only that file and not the two below; `/dev/null` means no profile.
2. `~/Library/Application Support/ErhaiStatus/profile.json5`
3. `/Library/Application Support/ErhaiStatus/profile.json5`

After changing a profile, quit the app and open it again.

## Format

The file is JSON5: it may have comments, unquoted keys and trailing commas. The top level is an object:

| Key | Description |
|---|---|
| `schema` | Must be `1`. |
| `device` | The device's appearance. |
| `platform` | The operating system or firmware project the device runs. |
| `hardware` | Sources of readings. |
| `controls` | The device's own quick controls. |
| `boot_switch` | Restarting into other operating systems. |
| `default_prefs` | Default settings on this device. |

Everything except `schema` is optional. Unknown keys are ignored and written to the system log (subsystem `org.erhai.status`, category `profile`); `log stream --predicate 'subsystem == "org.erhai.status"'` shows them.

### Values by language

Text that the app shows (the names of controls and boot targets, `cluster_names`, `upgrade`) may be a single value or an object by language, such as `{ en: "Auto-Rotate", "zh-Hans": "自动旋转" }`. The app takes the one that best matches the user's preferred languages, else `en`.

## Sources

Each entry of `hardware` is a source, written in one of three ways:

- **A constant**: a number or a string, such as `gpu_name: "Adreno 830"`.
- **A sysctl**: `{ sysctl: "<name>", scale: <factor> }`. Reads a 32-bit or 64-bit integer and multiplies it by `scale` (default 1).
- **An IORegistry property**: `{ iokit: "<class>", key: "<property>", scale: <factor> }`. Takes the first service of that IOKit class, reads its property and multiplies it by `scale`.
  - `/` in `key` names a member of a dictionary, such as `IODisplayParameters/brightness`.
  - `{i}` in `key` expands to 0, 1, 2 and on, for as long as the service has that property (at most 16): one value per CPU cluster, for example.
  - The property may be a number or a boolean, or a dictionary with `min`, `max` and `value` (as display parameters are), which reads as a percentage.

A service or sysctl that is not found is not an error: the row or part of a row it feeds is not shown. The app looks again at every refresh and keeps the service once it finds it, so a driver that loads after the app is fine. When a service is found but one reading fails, that item shows `--`.

## device

| Key | Description |
|---|---|
| `symbol` | The SF Symbols name of the icon at the top left of the panel, such as `ipad.landscape`. By default `laptopcomputer` on a Mac with a battery, `desktopcomputer` otherwise. |
| `name` | The device name in the panel's header; may be given per language. By default the product name the machine itself reports. A name too long for the header ends in an ellipsis and never covers the buttons on its right. |

The device name is not set in the profile: it is the `product-name` of the device tree's `/product` node, else `hw.model`.

## platform

Describes the operating system or firmware project the device runs. Everything else follows from these keys:

| Key | Description |
|---|---|
| `github` | The project's GitHub repository, `owner/name`. The name is the project's name and the owner its author, shown in the panel's title row and in About; the author pill opens the project's page; updates and release notes come from the repository's Releases. |
| `directory` | The directory of the installed release. The first line of `VERSION` is the version, optionally followed by `commit=<commit>`; `NOTICE` is linked as the third-party notices in About. With a version, the title row shows a version pill and the app checks for new versions of the project. |
| `upgrade` | The path of the upgrade guide in the repository, with an anchor if needed, by language if needed, such as `docs/INSTALL.en.md#upgrade`. The Upgrade Guide button in the release notes window opens it. |
| `manages_app` | `true` when the project installs, starts and updates ErhaiStatus: the panel then has no Open at Login, and the app does not check for its own new versions. |

## hardware

Frequencies are in MHz, temperatures in °C, the speed limit and brightness in percent. A maximum, limit or speed limit of 0 or less counts as not set.

| Slot | Unit | Where it shows |
|---|---|---|
| `cluster_freq` | MHz, one per cluster (with `{i}`) | The cluster frequencies at the bottom of the CPU card, and one row per cluster when expanded. Frequencies show per cluster only with this slot. |
| `cluster_max_freq` | MHz, one per cluster | Orders the clusters, fastest first; the limit of each cluster when there is no `cluster_limit_freq`. |
| `cluster_limit_freq` | MHz, one per cluster | Each cluster's current limit, shown as "current / limit GHz". |
| `cpu_temp` | °C | The bottom of the CPU card. |
| `cpu_speed_limit` | % | Cap in the power card's Thermal row. |
| `gpu_name` | string | The GPU row of the hardware card. Without it, the model IOAccelerator reports. |
| `gpu_max_freq` | MHz | The GPU row's frequency. |
| `gpu_limit_freq` | MHz | The GPU's current frequency limit. Shown as "limit / maximum MHz" only while it is below the maximum; otherwise the row shows the maximum alone. |
| `gpu_irq` | true when non-zero | When true, the GPU row ends in `IRQ`. |
| `gpu_temp` | °C | The GPU row. |
| `skin_temp` | °C | Body in the power card's Thermal row. |
| `refresh_rate` | Hz | The Display row's refresh rate, in place of the display mode's. |
| `brightness` | % | The Display row's brightness. |

Three more keys are not sources:

| Key | Description |
|---|---|
| `cluster_names` | The names of the CPU clusters, fastest first, by language if needed. Without it, the system's `hw.perflevelN.name`. |
| `network_classes` | Maps IOKit class names of network controllers to `wifi`, `ethernet`, `usb` or `cellular`. When an interface's service or one of its ancestors is such a class, the network card shows that kind. Other interfaces go by the type the system reports. |
| `network_kind_property` | The name of a registry property, on a network controller or a service above it, whose value is `wifi`, `ethernet`, `usb` or `cellular`. For a driver whose one controller class serves several kinds of network; looked at before `network_classes`. |
| `fast_charge` | Text that, found in the charger's description (in any case), marks fast charging. An input or a charger rating of 18 W or more also counts as fast. |
| `power` | `false` says the port has no power readings this app can use: no power card, no power item in the menu bar, and the three power settings are not offered on the Customize page. `true` by default. |

## controls

An array of switches, shown among the panel's quick controls and optionally as their own menu bar items. Every entry has:

| Key | Description |
|---|---|
| `id` | The identifier, also used for the control's placement in `default_prefs`. |
| `kind` | `preference-toggle`, `iokit-level` or `sysctl-toggle`, below. |
| `label` | The name shown, by language if needed. |
| `symbol` | An SF Symbols name, by default `switch.2`. |

`preference-toggle` turns a boolean in a preferences domain on and off:

| Key | Description |
|---|---|
| `domain` | The preferences domain, such as `org.example.daemon`. |
| `key` | The boolean key in that domain. |
| `invert` | When `true`, the switch is on while the key is false. |
| `notify` | An optional Darwin notification name: posted after a change, and on receipt the app reads the key again. |

`iokit-level` controls a driver's quantity that has levels, such as the brightness of a flashlight. A click turns it on and off; while it is on, its strength as a percentage of the highest level and the levels to choose from show below the buttons. It turns on at the level last chosen, at first the highest.

| Key | Description |
|---|---|
| `iokit` | The driver's IOKit class, which must let the logged-in user set its properties. |
| `set` | The property a request is written to: a level's value, or 0 for off. |
| `level` | The property that holds the value now, 0 for off. The panel shows only what it reads here. The driver sends `kIOMessageServicePropertyChange` when it changes. |
| `levels` | The levels to choose from, positive integers from low to high. |

An entry without `id`, `label` or a key its kind needs is ignored; `invert` and `notify` of `preference-toggle` are optional.

`sysctl-toggle` switches an integer the kernel keeps (a sysctl), 0 for off, such as a cellular modem's mobile data and data roaming. A kernel without the value has no such switch.

| Key | Meaning |
|---|---|
| `sysctl` | The sysctl's name. The logged-in user must be allowed to write it. |
| `save_domain`, `save_key` | Optional, both or neither: after a change that the kernel took, 0 or 1 is written as an integer under this key of this preferences domain, for the device's own login job to give the kernel again after the next start. |

## boot_switch

Shows Restart to … buttons at the bottom of the panel. The app writes the target into a property of an IOKit service and asks loginwindow to restart normally; the device's firmware or boot loader then reads the request.

| Key | Description |
|---|---|
| `iokit` | The IOKit class that takes the request. |
| `request` | The property the target's `id` is written to. |
| `pending` | The property that holds the pending request, a target `id`. While a request is pending, the panel shows "Next Boot: …" and a Cancel button. |
| `cancel_value` | What Cancel writes to `request`. |
| `targets` | The targets, below. |

Each target:

| Key | Description |
|---|---|
| `id` | What is written to `request`. |
| `label` | The name shown, by language if needed. By default the `id`. |
| `present` | An optional boolean property of the same service; when it is false the target is not shown, for a system that is not installed, for example. |
| `symbol` | The button's icon, by default `arrow.clockwise.circle`. |
| `button` | When `false`, no button: the name only shows while such a request, made elsewhere, is pending. |
| `update` | Optional, for the target whose restart is the first step of updating the platform: what the user does after the restart, by language if needed. While there is a new version, the release notes window has a Restart and Update button; it shows this text first, and on confirmation requests this target and restarts. Give it to one target only. |

Without any of the first five keys, or with no targets, the whole `boot_switch` is ignored.

A `boot_switch` can also use one integer sysctl in the kernel in place of an IOKit service: give `sysctl` (its name), `cancel_value` and `targets`, and leave out `iokit`, `request` and `pending`. A target's `id` is then the integer written, a value read back other than `cancel_value` is a pending request, and a target's `present` has no effect.

## cellular

For a device whose kernel driver offers the cellular modem's state as sysctls. The network card's details gain two rows: where the modem is registered (home network or roaming, connected or not, signal in bars) and the data used (today, this period). The More menu gains Network Operator (automatic, search, choose by hand) and the day of the month the usage period starts. The two switches, mobile data and data roaming, are `sysctl-toggle` controls.

| Key | Meaning |
|---|---|
| `state` | Integer. Bits 0 to 3 say where the modem is registered (1 the home network, 2 roaming, else not registered), bit 4 that a data connection is up, bits 8 to 15 the signal (0 to 31; more means not known), bits 16 to 19 the generation of the connection (2 to 5 for 2G to 5G; 0, also from a kernel that does not give it, means not known). The only required key. |
| `rx_bytes`, `tx_bytes` | 64-bit counters: bytes received and sent over the cellular network since the start. Usage is kept only with both. |
| `scan` | Integer. Writing 1 starts a search for networks; 1 or 2 read back mean it is under way, 3 done, 4 failed, a negative value that there is no modem in this start. |
| `operators` | String: the networks the last search found, one a line: number, state (bit 0 the home network, bit 1 not allowed), signal and name, tabs between. |
| `operator` | String. Reads as `mode number state` (mode `auto` or `manual`; state 1 and 2 switching, 3 taken, 4 refused); takes `auto` or a network's number of five or six digits. |
| `name` | String. The name of the network the modem is registered with, as the modem gives it; empty when not known. The panel and the menu call the network by it, with the generation ("Carrier 5G"): it heads the quick controls (the round buttons), with "connected · signal 4/5" at the right, and it is the network card's title while the cellular link carries the traffic. The name is shown and never written to a file. |
| `save_domain` | Optional. The chosen network (its number, or `auto`) is written under the key `operator` of this preferences domain, for the device's own login job to choose again after the next start. |

Usage is bytes a day and nothing else, in `~/Library/Application Support/ErhaiStatus/cellular-usage.json`, kept for about a year. The app reads, shows and stores no number of the device or of the SIM. The names of the networks are shown while the menu is open; only a network's number or `auto` is given to the driver or written down.

An optional `import_usage` names a usage file of the same form kept by an earlier tool (a path, `~` for the home folder). It is taken over once, when the app has no usage file of its own yet, and left as it is.

## actions

An array of things the device's kernel does when asked, shown in the More menu. The app writes an integer to a sysctl, then reads it twice a second (for a minute at most) until it is no longer `busy`, and shows the result that goes with the value read.

| Key | Meaning |
|---|---|
| `id` | Identifier. |
| `label` | The menu item's name; can be given per language. |
| `sysctl` | The integer sysctl's name. A kernel without it has no such item. |
| `value` | The value written, 1 by default. |
| `present` | Optional name of an integer sysctl; the item is shown only while it reads 1. |
| `busy` | The value that means still under way, 1 by default. |
| `results` | A map from the result (as a string, such as `"2"` or `"-1"`) to `{ title, text }`, which can be given per language; `default` is for values not listed. |

## display_sizes

With this section the More menu has Display Size: the built-in panel's sharp sizes (the modes with two pixels a point, and the panel's own width at one pixel a point), switched with the system's own display calls, so macOS remembers the choice. A new size is tried first and kept only when confirmed within 15 seconds; otherwise the earlier size comes back.

| Key | Meaning |
|---|---|
| `native_width` | The panel's own width in pixels. With it the panel's own size is listed, and each size is named by its scale when that is a step of 25 percent. |
| `recommended_percent` | Optional: the scale marked as recommended. |
| `draws_sysctl` | Optional name of an integer sysctl: after every change the pixels across macOS now draws at are written to it, for a display driver that scales by itself. |

## default_prefs

Default settings on this device, over the app's built-in ones. What the user changed still wins; Reset Defaults returns to these values.

| Key | Type | Built-in | Description |
|---|---|---|---|
| `ShowCPU` | boolean | yes | CPU usage in the menu bar. |
| `ShowMemory` | boolean | yes | Memory usage in the menu bar. |
| `ShowBarNetwork` | boolean | yes | Network throughput in the menu bar. |
| `ShowPower` | boolean | yes | Charging power in the menu bar. |
| `ShowPowerOnBattery` | boolean | no | The system's draw in the menu bar on battery. |
| `BarNetDualStacked` | boolean | no | Upload and download in two rows. |
| `ShowPanelCompute` | boolean | yes | CPU and memory in the panel. |
| `ShowPanelNetwork` | boolean | yes | Network in the panel. |
| `ShowPanelPower` | boolean | yes | Power and thermal in the panel. |
| `ShowPanelBootSwitch` | boolean | yes | Restarting into other systems in the panel. |
| `ExpandAllDetails` | boolean | no | The panel opens with every parameter shown. |
| `ReverseMouseScroll` | boolean | no | Reversed scrolling for mice. |
| `ReverseTrackpadScroll` | boolean | no | Reversed scrolling for trackpads. |
| `RefreshIntervalSec` | number | 2 | The menu bar's refresh interval: 1, 2, 5 or 10. The open panel refreshes every second. |
| `ShowControl.<id>` | boolean | yes | The control in the panel. |
| `BarControl.<id>` | boolean | no | The control as its own menu bar item. |

`<id>` is an `id` from `controls`, or `keep-awake`, `reverse-mouse` or `reverse-trackpad` for the built-in controls.
