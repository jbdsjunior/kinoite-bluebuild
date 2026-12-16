function isCenterable(w) {
    return Boolean(
        w &&
        w.normalWindow &&
        !w.fullScreen &&
        !w.minimized &&
        !w.modal &&
        !w.transientFor &&
        w.moveable &&
        !w.skipTaskbar
    );
}

function centerWindow(w) {
    if (!isCenterable(w)) {
        return false;
    }
    if (w.width <= 0 || w.height <= 0) {
        return false;
    }
    var area = workspace.clientArea(KWin.PlacementArea, w);
    if (w.width >= area.width - 2 && w.height >= area.height - 2) {
        return true;
    }
    var targetX = Math.round(area.x + (area.width - w.width) / 2);
    var targetY = Math.round(area.y + (area.height - w.height) / 2);
    var geometry = w.frameGeometry;
    // Native Placement=Centered may already have positioned the window; avoid a
    // redundant geometry write (and the resulting repaint) in that case.
    if (geometry.x === targetX && geometry.y === targetY) {
        return true;
    }
    w.frameGeometry = {
        x: targetX,
        y: targetY,
        width: w.width,
        height: w.height
    };
    return true;
}

workspace.windowAdded.connect(function (w) {
    if (!isCenterable(w)) {
        return;
    }
    if (centerWindow(w)) {
        return;
    }
    function onGeometryChanged() {
        if (w.width > 0 && w.height > 0) {
            // Disconnect only once centered (or no longer centerable);
            // disconnecting unconditionally first would lose the retry.
            if (centerWindow(w) || !isCenterable(w)) {
                w.frameGeometryChanged.disconnect(onGeometryChanged);
            }
        }
    }
    w.frameGeometryChanged.connect(onGeometryChanged);
});
