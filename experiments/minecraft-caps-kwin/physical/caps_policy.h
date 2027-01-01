// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
namespace MinecraftCaps {
struct Evidence {
    bool optedIn, nativeSource, unlocked, sameFocus, normalWindow, noGrab,
         peerVerified, liveProcess, launcher, profile, runtime;
    constexpr bool eligible() const {
        return optedIn && nativeSource && unlocked && sameFocus && normalWindow && noGrab &&
               peerVerified && liveProcess && launcher && profile && runtime;
    }
};
enum class Edge { Down, Repeat, Up };
enum class Action { Stock, DeliverWithoutLock, Ignore };
struct Pair {
    // libinput emits only the first seat press and last seat release.
    // A release may come from a different keyboard. Never reclassify it.
    bool scoped = false;
    constexpr bool rejectWhileHeld(Edge edge, bool sameStream) const {
        return scoped && (edge != Edge::Up || !sameStream);
    }
    constexpr Action decide(Edge edge, bool seatDown, bool eligible) {
        if (edge == Edge::Up) {
            const bool before = scoped;
            scoped = false;
            return before ? Action::DeliverWithoutLock : Action::Stock;
        }
        if (edge == Edge::Repeat || seatDown)
            return scoped ? Action::Ignore : Action::Stock;
        scoped = eligible;
        return scoped ? Action::DeliverWithoutLock : Action::Stock;
    }
};
}
