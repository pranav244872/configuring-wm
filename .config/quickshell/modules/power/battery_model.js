// Pure low-battery warning decisions (20% low, 10% critical, 25% rearm hysteresis).
function decide(level, warnedLow, warnedCritical, low, critical, rearm) {
    if (level > rearm)
        return { warn: false, warnedLow: false, warnedCritical: false };

    if (level <= critical)
        return { warn: !warnedCritical, warnedLow: true, warnedCritical: true };

    if (level <= low && !warnedLow && !warnedCritical)
        return { warn: true, warnedLow: true, warnedCritical: false };

    return { warn: false, warnedLow: warnedLow || warnedCritical,
             warnedCritical: warnedCritical };
}
