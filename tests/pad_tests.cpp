#include "lock_gate.h"
#include "pad_device.h"
#include "session.h"

#include <QFile>
#include <QTemporaryDir>
#include <QTest>

#include <linux/input.h>

#include <csignal>

using Actions = PadMapper::Actions;

namespace {
const AxisRange kStick{-32768, 32767, 128}, kTrigger{0, 1023, 0}, kHat{-1, 1, 0};
const std::map<int, AxisRange> kXboxUsb{{ABS_X, kStick}, {ABS_Y, kStick}, {ABS_RX, kStick}, {ABS_RY, kStick},
                                        {ABS_Z, kTrigger}, {ABS_RZ, kTrigger}, {ABS_HAT0X, kHat}, {ABS_HAT0Y, kHat}};
const AxisRange kBtStick{0, 65535, 4095};
const std::map<int, AxisRange> kXboxBluetooth{{ABS_X, kBtStick}, {ABS_Y, kBtStick}, {ABS_Z, kBtStick}, {ABS_RZ, kBtStick},
                                              {ABS_BRAKE, kTrigger}, {ABS_GAS, kTrigger}, {ABS_HAT0X, kHat}, {ABS_HAT0Y, kHat}};
}

class PadTests : public QObject {
    Q_OBJECT

    static Actions feed(PadMapper &mapper, std::initializer_list<std::array<int, 3>> events, int64_t now = 0)
    {
        Actions out;
        for (const auto &event : events)
            mapper.event(event[0], event[1], event[2], now, out);
        return out;
    }

private slots:
    void xboxButtons()
    {
        PadMapper pad(makeProfile(0x045e, "xpad", kXboxUsb));
        QCOMPARE(feed(pad, {{EV_KEY, BTN_A, 1}, {EV_KEY, BTN_A, 0}, {EV_KEY, BTN_B, 1}, {EV_KEY, BTN_X, 1}, {EV_KEY, BTN_Y, 1},
                            {EV_KEY, BTN_TL, 1}, {EV_KEY, BTN_TR, 1}, {EV_KEY, BTN_START, 1}, {EV_KEY, BTN_START, 0}, {EV_KEY, BTN_MODE, 1}}),
                 Actions({"accept", "back", "options", "discard", "prevTab", "nextTab", "menu", "guide"}));
    }

    void viewAndRightShoulderTakeAScreenshot()
    {
        PadMapper pad(makeProfile(0x045e, "xpad", kXboxUsb));
        QCOMPARE(feed(pad, {{EV_KEY, BTN_SELECT, 1}, {EV_KEY, BTN_TR, 1}}), Actions({"screenshot"}));
        Actions repeated;
        pad.tick(5000, repeated);
        QCOMPARE(repeated, Actions());
        QCOMPARE(feed(pad, {{EV_KEY, BTN_TR, 0}, {EV_KEY, BTN_TR, 1}, {EV_KEY, BTN_TR, 0}, {EV_KEY, BTN_SELECT, 0}}), Actions({"screenshot"}));
        QCOMPARE(feed(pad, {{EV_KEY, BTN_TR, 1}}), Actions({"nextTab"}));
    }

    void otherPadsNameTheirButtonsByPosition()
    {
        PadMapper pad(makeProfile(0x054c, "playstation", kXboxUsb));
        QCOMPARE(feed(pad, {{EV_KEY, BTN_NORTH, 1}, {EV_KEY, BTN_WEST, 1}}), Actions({"discard", "options"}));
    }

    void nintendoPadsGoByTheirLetters()
    {
        PadMapper pad(makeProfile(0x057e, "nintendo", kXboxUsb));
        QCOMPARE(feed(pad, {{EV_KEY, BTN_EAST, 1}, {EV_KEY, BTN_SOUTH, 1}, {EV_KEY, BTN_NORTH, 1}, {EV_KEY, BTN_WEST, 1}}),
                 Actions({"accept", "back", "options", "discard"}));
    }

    void steamControllerNamesItsButtonsLikeXbox()
    {
        PadMapper pad(makeProfile(0x28de, "hid-steam", {}));
        QCOMPARE(feed(pad, {{EV_KEY, BTN_X, 1}, {EV_KEY, BTN_Y, 1}}), Actions({"options", "discard"}));
    }

    void identifiersMatchOtherDatabases()
    {
        const input_id dualSense{BUS_USB, 0x054c, 0x0ce6, 0x8111};
        QCOMPARE(padId(dualSense), "054c:0ce6");
        QCOMPARE(sdlGuid(dualSense), "030000004c050000e60c000011810000");
    }

    void dpadAsHatOrButtons()
    {
        PadMapper hat(makeProfile(0x045e, "xpad", kXboxUsb));
        QCOMPARE(feed(hat, {{EV_ABS, ABS_HAT0X, -1}, {EV_ABS, ABS_HAT0X, 0}, {EV_ABS, ABS_HAT0Y, 1}}), Actions({"left", "down"}));
        PadMapper keys(makeProfile(0x057e, "nintendo", kXboxUsb));
        QCOMPARE(feed(keys, {{EV_KEY, BTN_DPAD_RIGHT, 1}, {EV_KEY, BTN_DPAD_RIGHT, 0}, {EV_KEY, BTN_DPAD_UP, 1}}), Actions({"right", "up"}));
    }

    void triggersFireOncePerPull()
    {
        PadMapper usb(makeProfile(0x045e, "xpad", kXboxUsb));
        QCOMPARE(feed(usb, {{EV_ABS, ABS_Z, 300}, {EV_ABS, ABS_Z, 700}, {EV_ABS, ABS_Z, 1023}, {EV_ABS, ABS_Z, 400},
                            {EV_ABS, ABS_Z, 900}, {EV_ABS, ABS_Z, 0}, {EV_ABS, ABS_RZ, 1023}}),
                 Actions({"prevLetter", "nextLetter"}));
        PadMapper both(makeProfile(0x054c, "playstation", kXboxUsb));
        QCOMPARE(feed(both, {{EV_KEY, BTN_TR2, 1}, {EV_ABS, ABS_RZ, 1000}, {EV_KEY, BTN_TR2, 0}, {EV_ABS, ABS_RZ, 0}}),
                 Actions({"nextLetter"}));
    }

    void bluetoothRightStickIsNotATrigger()
    {
        PadMapper pad(makeProfile(0x045e, "hid-generic", kXboxBluetooth));
        QCOMPARE(feed(pad, {{EV_ABS, ABS_Z, 65535}, {EV_ABS, ABS_RZ, 65535}}), Actions());
        QCOMPARE(feed(pad, {{EV_ABS, ABS_BRAKE, 1023}, {EV_ABS, ABS_GAS, 1023}, {EV_KEY, KEY_HOMEPAGE, 1}}),
                 Actions({"prevLetter", "nextLetter", "guide"}));
    }

    void stickIgnoresDriftAndFlicker()
    {
        PadMapper pad(makeProfile(0x045e, "hid-generic", kXboxBluetooth));
        QCOMPARE(feed(pad, {{EV_ABS, ABS_X, 34000}, {EV_ABS, ABS_X, 48000}}), Actions());
        QCOMPARE(feed(pad, {{EV_ABS, ABS_X, 60000}, {EV_ABS, ABS_X, 47000}, {EV_ABS, ABS_X, 60000}}), Actions({"right"}));
        QCOMPARE(feed(pad, {{EV_ABS, ABS_X, 32768}, {EV_ABS, ABS_Y, 0}}), Actions({"up"}));
    }

    void heldDirectionsRepeat()
    {
        PadMapper pad(makeProfile(0x045e, "xpad", kXboxUsb));
        QCOMPARE(pad.timeout(0), -1);
        feed(pad, {{EV_ABS, ABS_HAT0Y, 1}}, 1000);
        QCOMPARE(pad.timeout(1000), 400);
        Actions out;
        pad.tick(1399, out);
        QCOMPARE(out, Actions());
        pad.tick(1400, out);
        pad.tick(1510, out);
        QCOMPARE(out, Actions({"down", "down"}));
        feed(pad, {{EV_ABS, ABS_HAT0Y, 0}}, 1520);
        QCOMPARE(pad.timeout(1520), -1);
    }

    void heldShouldersRepeatMarked()
    {
        PadMapper pad(makeProfile(0x045e, "xpad", kXboxUsb));
        QCOMPARE(feed(pad, {{EV_ABS, ABS_RZ, 1023}}, 1000), Actions({"nextLetter"}));
        Actions out;
        pad.tick(1400, out);
        pad.tick(1510, out);
        QCOMPARE(out, Actions({"+nextLetter", "+nextLetter"}));
        feed(pad, {{EV_ABS, ABS_RZ, 0}, {EV_KEY, BTN_TL, 1}, {EV_KEY, BTN_TL, 0}}, 1520);
        QCOMPARE(pad.timeout(1520), -1);
    }

    void viewAndStartOpenTheTools()
    {
        PadMapper pad(makeProfile(0x045e, "xpad", kXboxUsb));
        const Actions tools({"tools"});
        QCOMPARE(feed(pad, {{EV_KEY, BTN_SELECT, 1}, {EV_KEY, BTN_START, 1}, {EV_KEY, BTN_START, 0}, {EV_KEY, BTN_SELECT, 0}}), tools);
        QCOMPARE(feed(pad, {{EV_KEY, BTN_START, 1}, {EV_KEY, BTN_SELECT, 1}, {EV_KEY, BTN_SELECT, 0}, {EV_KEY, BTN_START, 0}}), tools);
        QCOMPARE(feed(pad, {{EV_KEY, BTN_SELECT, 1}, {EV_KEY, BTN_SELECT, 0}}), Actions());
        QCOMPARE(feed(pad, {{EV_KEY, BTN_START, 1}, {EV_KEY, BTN_START, 0}}), Actions({"menu"}));
    }

    void releaseAfterResetIsIgnored()
    {
        PadMapper pad(makeProfile(0x045e, "xpad", kXboxUsb));
        feed(pad, {{EV_KEY, BTN_SELECT, 1}, {EV_KEY, BTN_START, 1}});
        pad.reset();
        QCOMPARE(feed(pad, {{EV_KEY, BTN_START, 0}, {EV_KEY, BTN_SELECT, 0}}), Actions());
    }

    void nothingGetsPastTheLockScreen()
    {
        LockGate gate([] { return false; });
        for (const bool listening : {true, false})
            QCOMPARE(gate.allowed({"guide", "tools", "screenshot", "up", "accept", "+nextTab"}, listening, 1000), Actions());
    }

    void movingAsksAboutTheLockOnceInAWhile()
    {
        int asked = 0;
        bool unlocked = true;
        LockGate gate([&] { ++asked; return unlocked; });
        QCOMPARE(gate.allowed({"up", "down", "+nextTab"}, true, 1000), Actions({"up", "down", "+nextTab"}));
        QCOMPARE(asked, 1);
        gate.allowed({"up"}, true, 1249);
        QCOMPARE(asked, 1);
        unlocked = false;
        QCOMPARE(gate.allowed({"up"}, true, 1250), Actions());
        QCOMPARE(gate.allowed({"up"}, true, 1251), Actions());
        QCOMPARE(asked, 3);
    }

    void everythingElseAlwaysAsks()
    {
        bool unlocked = true;
        LockGate gate([&] { return unlocked; });
        QCOMPARE(gate.allowed({"up"}, true, 1000), Actions({"up"}));
        unlocked = false;
        for (const char *action : {"accept", "back", "menu", "options", "discard", "guide", "tools"}) {
            unlocked = true;
            gate.allowed({"up"}, true, 1000);
            unlocked = false;
            QCOMPARE(gate.allowed({action}, true, 1001), Actions());
            QCOMPARE(gate.allowed({"up"}, true, 1002), Actions());
        }
    }

    void withNoWindowOnlyWhatOpensOneCounts()
    {
        int asked = 0;
        LockGate gate([&] { ++asked; return true; });
        QCOMPARE(gate.allowed({"up", "accept"}, false, 1000), Actions());
        QCOMPARE(asked, 0);
        QCOMPARE(gate.allowed({"up", "guide", "tools", "screenshot"}, false, 1000), Actions({"guide", "tools", "screenshot"}));
    }

    void onlyAnUnlockedSessionCounts()
    {
        signal(SIGCHLD, SIG_IGN);
        QTemporaryDir folder;
        const QByteArray path = qgetenv("PATH");
        qputenv("PATH", folder.path().toUtf8() + ":/usr/bin:/bin");
        QFile command(folder.filePath("omarchy-hyprland-session-locked"));
        for (const auto &[status, unlocked] : {std::pair{0, false}, {1, true}, {2, false}}) {
            QVERIFY(command.open(QFile::WriteOnly));
            command.write("#!/bin/sh\nexit " + QByteArray::number(status) + "\n");
            command.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
            command.close();
            QCOMPARE(sessionUnlocked(), unlocked);
        }
        qputenv("PATH", path);
        signal(SIGCHLD, SIG_DFL);
    }
};

QTEST_GUILESS_MAIN(PadTests)
#include "pad_tests.moc"
