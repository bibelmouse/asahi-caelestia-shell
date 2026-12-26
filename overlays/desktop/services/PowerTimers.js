// Screen and sleep deadlines are measured from the start of inactivity.
function idleDeadlines(policy, locked) {
    const scale = locked ? 1000 / 3 : 1000;
    const screen = Math.round(policy.screenSeconds * scale);
    return {
        screen: policy.screenOff ? screen : null,
        sleep: policy.autoSleep ? (policy.screenOff ? screen : 0) + Math.round(policy.sleepSeconds * scale) : null,
    };
}

function idleLockRemaining(policy, locked, blankElapsed) {
    return policy.screenOff && policy.idleLock && !locked && blankElapsed !== null
        ? policy.lockSeconds * 1000 - blankElapsed : null;
}

function isDue(elapsed, deadline) {
    return deadline !== null && elapsed >= deadline;
}

function sleepReason(keyElapsed, lidElapsed, idleElapsed, policy, locked, media, keepAwake) {
    if (lidElapsed !== null)
        return policy.lidSleep && lidElapsed >= policy.lidSeconds * 1000 ? "lid" : "";
    if (keyElapsed !== null)
        return keyElapsed >= 30000 ? "key" : "";
    return idleElapsed !== null && !media && !keepAwake
        && isDue(idleElapsed, idleDeadlines(policy, locked).sleep) ? "idle" : "";
}
