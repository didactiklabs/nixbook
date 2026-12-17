pragma Singleton

import qs.services
import qs.modules.common
import Quickshell
import Quickshell.Services.UPower
import QtQuick
import Quickshell.Io

Singleton {
    id: root
    property bool available: UPower.displayDevice.isLaptopBattery
    property var chargeState: UPower.displayDevice.state
    property bool isCharging: chargeState == UPowerDeviceState.Charging
    // On AC, whatever the battery does: full, held at a charge threshold
    // (PendingCharge) or briefly discharging under load. Testing the charge
    // state played the unplug sound on reaching 100 % and could raise
    // low-battery alerts or suspend while plugged in.
    property bool isPluggedIn: !UPower.onBattery
    property real percentage: UPower.displayDevice?.percentage ?? 1
    readonly property bool allowAutomaticSuspend: Config.options.battery.automaticSuspend
    readonly property bool soundEnabled: Config.options.sounds.battery

    property bool isLow: available && (percentage <= Config.options.battery.low / 100)
    property bool isCritical: available && (percentage <= Config.options.battery.critical / 100)
    property bool isSuspending: available && (percentage <= Config.options.battery.suspend / 100)
    property bool isFull: available && (percentage >= Config.options.battery.full / 100)

    // Plugged in, but the charger gives less than the computer uses (a
    // phone charger, a low-power USB-C hub, or a fair one under a long heavy
    // job): the battery empties while UPower says "charging". Seen as the
    // level falling `drainPoints` without rising in between, or staying under
    // the low threshold `stallMs` without rising (an empty battery at the
    // shell's start can't fall any further). A brief dip under load doesn't
    // count; the level rising again or unplugging clears it.
    property bool chargerTooWeak: false
    // What heavy optional work (and power saving) should go by: on battery,
    // or on a charger that can't keep up.
    readonly property bool runningOnBattery: available && (!isPluggedIn || chargerTooWeak)
    readonly property real drainPoints: 0.03
    readonly property int stallMs: 10 * 60 * 1000
    property real _acHigh: -1 // level the fall is measured from
    property real _acLow: -1  // lowest level since

    function _resetAc() {
        root._acHigh = root.percentage;
        root._acLow = root.percentage;
        root.chargerTooWeak = false;
        stallTimer.restart();
    }
    function _checkAc() {
        if (!root.available || !root.isPluggedIn) return;
        if (root._acLow < 0) { root._resetAc(); return; }
        if (root.percentage >= root._acLow + 0.015) { root._resetAc(); return; } // rising
        root._acLow = Math.min(root._acLow, root.percentage);
        if (root._acHigh - root._acLow >= root.drainPoints) root.chargerTooWeak = true;
    }
    onPercentageChanged: root._checkAc()
    Component.onCompleted: {
        root._sample();
        root._checkAc();
        root.refreshChargeLimit();
    }

    Timer {
        id: stallTimer
        interval: root.stallMs
        running: root.available && root.isPluggedIn && !root.chargerTooWeak
            && root.percentage < Config.options.battery.low / 100
        onTriggered: root.chargerTooWeak = true
    }

    onChargerTooWeakChanged: {
        if (!root.available || !chargerTooWeak) return;
        Quickshell.execDetached([
            "notify-send",
            Translation.tr("Charger not keeping up"),
            Translation.tr("The battery is not charging while plugged in (%1%). Use a more powerful charger; heavy background work is paused meanwhile.").arg(Math.round(root.percentage * 100)),
            "-a", "Shell",
            "--hint=int:transient:1",
        ]);
    }

    property bool isLowAndNotCharging: isLow && !isPluggedIn
    property bool isCriticalAndNotCharging: isCritical && !isPluggedIn
    property bool isSuspendingAndNotCharging: allowAutomaticSuspend && isSuspending && !isPluggedIn
    property bool isFullAndCharging: isFull && isCharging

    // The level charging stops at (the kernel's charge_control_end_threshold),
    // read and set through `nixbook-charge-limit` (scripts/charge-limit.sh):
    // a battery kept under 100 % on the charger lasts longer. 0: this battery
    // has no such limit. Read at the start and when the battery panel opens,
    // never polled.
    property int chargeLimit: 0
    property bool chargeLimitSettable: false
    property string chargeLimitError: ""
    readonly property bool chargeLimitBusy: chargeLimitProc.running
    property int _limitWanted: 0
    // On the charger and not charging because the limit is reached.
    readonly property bool heldAtLimit: available && isPluggedIn && !isCharging
        && chargeState != UPowerDeviceState.FullyCharged
        && chargeLimit > 0 && chargeLimit < 100
        && percentage * 100 >= chargeLimit - 2

    function refreshChargeLimit() {
        if (!root.available || chargeLimitProc.running) return;
        chargeLimitProc.command = ["nixbook-charge-limit", "status"];
        chargeLimitProc.running = true;
    }
    function setChargeLimit(percent) {
        if (chargeLimitProc.running) {
            root._limitWanted = percent; // the latest choice wins
            return;
        }
        root.chargeLimitError = "";
        root.chargeLimit = percent; // shown at once; the answer corrects it
        chargeLimitProc.command = ["nixbook-charge-limit", "set", String(percent)];
        chargeLimitProc.running = true;
    }
    onAvailableChanged: if (available) root.refreshChargeLimit()

    Process {
        id: chargeLimitProc
        stdout: StdioCollector {
            id: chargeLimitOut
            onStreamFinished: {
                let answer = null;
                try {
                    answer = JSON.parse(chargeLimitOut.text.trim());
                } catch (e) {
                    return;
                }
                root.chargeLimit = answer.limit ?? 0;
                root.chargeLimitSettable = answer.canSet ?? false;
                root.chargeLimitError = answer.error ?? "";
            }
        }
        onExited: {
            if (root._limitWanted <= 0) return;
            const percent = root._limitWanted;
            root._limitWanted = 0;
            Qt.callLater(() => root.setChargeLimit(percent));
        }
    }

    // UPower's own draw: one reading of the battery's current every 30 s,
    // which swings ±30 % from one second to the next.
    property real energyRate: UPower.displayDevice.changeRate

    // Remaining time, estimated here rather than taken from UPower: its
    // time is the energy left divided by that single reading, so it jumped
    // between 3 and 4.6 h every 30 s, and time to full went to 100 % even
    // with a charge limit. Two measures of the draw, from the moment the
    // battery last started charging or discharging:
    // - the readings, averaged over time (`avgTau` s; a plain mean until
    //   then), which follows a change of load within minutes;
    // - the energy between the battery's own level steps (its firmware may
    //   report the charge in steps, 1 % on totoro: about every 4 min), over
    //   the last `slopeWindowMs`, once they span `slopeMinMs`: the true drain.
    // `averagePower` is their mean (the first alone until the second is
    // known, or when they differ by more than `slopeAgree`: the load
    // changed, and the steps are measured again from the latest). A gap
    // without readings (sleep) starts again; so does a change of direction.
    // `estimating` for the first minute.
    readonly property real avgTau: 300
    readonly property real slopeWindowMs: 30 * 60 * 1000
    readonly property real slopeMinMs: 12 * 60 * 1000
    readonly property real gapMs: 150 * 1000
    readonly property real slopeAgree: 0.2
    property real averagePower: 0
    property bool estimating: true
    // -1 discharging, 1 charging, 0 neither (full, held at the limit).
    readonly property int powerDirection: isCharging ? 1
        : (chargeState == UPowerDeviceState.Discharging ? -1 : 0)
    // The level the computer stops at: automatic suspend, else empty.
    readonly property real emptyLevel: available && allowAutomaticSuspend
        ? Config.options.battery.suspend / 100 : 0
    // The level charging stops at.
    readonly property real fullLevel: chargeLimit > 0 && chargeLimit < 100 ? chargeLimit / 100 : 1
    readonly property real _capacity: UPower.displayDevice?.energyCapacity ?? 0
    // Seconds, 0 when unknown.
    readonly property real timeToEmpty: powerDirection < 0 && averagePower > 0.1
        ? Math.max(0, (percentage - emptyLevel) * _capacity / averagePower * 3600) : 0
    readonly property real timeToFull: powerDirection > 0 && averagePower > 0.1
        ? Math.max(0, (fullLevel - percentage) * _capacity / averagePower * 3600) : 0

    // Not properties: changed at every reading, read only through averagePower.
    property var _est: ({ dir: 0, t: 0, rate: 0, avg: 0, weight: 0, energy: -1, edges: [] })

    function _sample() {
        const est = root._est;
        const now = Date.now();
        const dir = root.available ? root.powerDirection : 0;
        const rate = Math.abs(UPower.displayDevice?.changeRate ?? 0);
        const energy = UPower.displayDevice?.energy ?? 0;
        if (dir !== est.dir || dir === 0 || now - est.t > root.gapMs) {
            est.dir = dir;
            est.avg = rate;
            est.weight = 0;
            est.edges = [];
            est.energy = energy; // the level may have held a while: not a step
        } else {
            const dt = (now - est.t) / 1000;
            est.weight += dt;
            // The previous reading held until now.
            const a = Math.max(1 - Math.exp(-dt / root.avgTau), est.weight > 0 ? dt / est.weight : 1);
            est.avg += a * (est.rate - est.avg);
            if (energy !== est.energy) {
                est.edges.push({ t: now, e: energy });
                est.energy = energy;
                while (est.edges.length > 2 && now - est.edges[0].t > root.slopeWindowMs)
                    est.edges.shift();
            }
        }
        est.t = now;
        est.rate = rate;

        let power = est.avg;
        const edges = est.edges;
        if (edges.length >= 2) {
            const first = edges[0], last = edges[edges.length - 1];
            const span = last.t - first.t;
            if (span >= root.slopeMinMs) {
                const slope = Math.abs(last.e - first.e) / (span / 3600000);
                // Far from the readings: the load changed within the window
                // (a game started): measure the steps again from here.
                if (Math.abs(slope - power) > root.slopeAgree * power)
                    est.edges = [last];
                else
                    power = (power + slope) / 2;
            }
        }
        root.averagePower = dir === 0 ? 0 : power;
        root.estimating = dir !== 0 && est.weight < 60;
    }
    Connections {
        target: UPower.displayDevice
        function onChangeRateChanged() { root._sample(); }
        function onEnergyChanged() { root._sample(); }
    }
    onPowerDirectionChanged: root._sample()
    // UPower reads the battery every 30 s, but a reading equal to the last
    // sends nothing: keep the average moving meanwhile.
    Timer {
        interval: 60 * 1000
        repeat: true
        running: root.available && root.powerDirection !== 0
        onTriggered: root._sample()
    }

    property real health: (function() {
        const devList = UPower.devices.values;
        for (let i = 0; i < devList.length; ++i) {
            const dev = devList[i];
            if (dev.isLaptopBattery && dev.healthSupported) {
                const health = dev.healthPercentage;
                if (health === 0) {
                    return 0.01;
                } else if (health < 1) {
                    return health * 100;
                } else {
                    return health;
                }
            }
        }
        return 0;
    })()

    property int chargeCycles: (function() {
        const devList = UPower.devices.values;
        for (let i = 0; i < devList.length; ++i) {
            const dev = devList[i];
            if (dev.isLaptopBattery) {
                return dev.chargeCycles ?? -1
            }
        }
        return -1
    })()

    onIsLowAndNotChargingChanged: {
        if (!root.available || !isLowAndNotCharging) return;
        Quickshell.execDetached([
            "notify-send", 
            Translation.tr("Low battery"), 
            Translation.tr("Consider plugging in your device"), 
            "-u", "critical",
            "-a", "Shell",
            "--hint=int:transient:1",
        ])

        if (root.soundEnabled) Audio.playSystemSound("dialog-warning");
    }

    onIsCriticalAndNotChargingChanged: {
        if (!root.available || !isCriticalAndNotCharging) return;
        Quickshell.execDetached([
            "notify-send", 
            Translation.tr("Critically low battery"), 
            Translation.tr("Please charge!\nAutomatic suspend triggers at %1%").arg(Config.options.battery.suspend), 
            "-u", "critical",
            "-a", "Shell",
            "--hint=int:transient:1",
        ]);

        if (root.soundEnabled) Audio.playSystemSound("suspend-error");
    }

    onIsSuspendingAndNotChargingChanged: {
        if (root.available && isSuspendingAndNotCharging) {
            Quickshell.execDetached(["bash", "-c", `systemctl suspend || loginctl suspend`]);
        }
    }

    onIsFullAndChargingChanged: {
        if (!root.available || !isFullAndCharging) return;
        Quickshell.execDetached([
            "notify-send",
            Translation.tr("Battery full"),
            Translation.tr("Please unplug the charger"),
            "-a", "Shell",
            "--hint=int:transient:1",
        ]);

        if (root.soundEnabled) Audio.playSystemSound("complete");
    }

    onIsPluggedInChanged: {
        if (isPluggedIn) root._resetAc(); else root.chargerTooWeak = false;
        if (!root.available || !root.soundEnabled) return;
        if (isPluggedIn) {
            Audio.playSystemSound("power-plug")
        } else {
            Audio.playSystemSound("power-unplug")
        }
    }
}
