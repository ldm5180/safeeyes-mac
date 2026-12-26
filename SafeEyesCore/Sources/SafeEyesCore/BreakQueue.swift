// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/model.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later

/// Decides which break comes next. Long breaks come round once enough short ones have finished.
public struct BreakQueue {
    private var shorts: [Break]
    private var longs: [Break]

    public init?(config: Config, random: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        shorts = []
        longs = []
        if config.shortBreaks.isEmpty && config.longBreaks.isEmpty { return nil }
    }
}
