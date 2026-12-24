// Which windows a folder's strip cuts into, and their borders, from what
// Hyprland says: [monitors, clients, active window, border size, active
// border color, inactive border color], as `hyprctl -j` prints each.

function color(option) {
  // "ff5fb8b1 0deg", or several colors for a gradient, whose first is used.
  var first = String(option && option.gradient || "").trim().split(/\s+/)[0]
  return /^[0-9a-fA-F]{8}$/.test(first) ? "#" + first : ""
}

// The windows showing on a screen, topmost first, with their borders.
function read(state, screenName) {
  var empty = { size: 0, windows: [] }
  if (!Array.isArray(state) || state.length < 6) return empty
  var monitor = (state[0] || []).filter(function(m) { return m.name === screenName })[0]
  if (!monitor) return empty
  var size = Math.max(0, Math.min(20, Number(state[3] && state[3].int) || 0))
  var special = monitor.specialWorkspace && monitor.specialWorkspace.name || ""
  var active = state[2] && state[2].address || ""
  var windows = (state[1] || []).filter(function(w) {
    if (!w.mapped || w.hidden || w.monitor !== monitor.id || !w.workspace) return false
    return w.pinned || w.workspace.id === monitor.activeWorkspace.id || (special && w.workspace.name === special)
  })
  function layer(w) { return (special && w.workspace.name === special ? 2 : 0) + (w.floating ? 1 : 0) }
  windows.sort(function(a, b) { return layer(b) - layer(a) || a.focusHistoryID - b.focusHistoryID })
  return {
    size: size,
    scale: Number(monitor.scale) || 1,
    windows: windows.map(function(w) {
      return { x: w.at[0] - size, y: w.at[1] - size, width: w.size[0] + size * 2, height: w.size[1] + size * 2,
               color: color(w.address === active ? state[4] : state[5]) }
    })
  }
}

// Those a rectangle touches: the topmost alone where it covers all of it.
function under(windows, x, y, width, height) {
  var found = []
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i]
    if (x >= w.x + w.width || y >= w.y + w.height || x + width <= w.x || y + height <= w.y) continue
    found.push(w)
    if (x >= w.x && x + width <= w.x + w.width) break
  }
  return found
}

if (typeof module !== "undefined") module.exports = { color, read, under }
