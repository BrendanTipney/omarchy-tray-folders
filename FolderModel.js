// The icons a tray folder can wear: folder shapes first, then plain marks.
// A folder takes its name from its icon (i18n "icon.<id>") unless its entry in
// shell.json has a "name".
var icons = [
  { id: "folder", glyph: "󰉋" },
  { id: "folder-open", glyph: "󰝰" },
  { id: "folder-multiple", glyph: "󰉓" },
  { id: "folder-cog", glyph: "󱁿" },
  { id: "folder-wrench", glyph: "󱧼" },
  { id: "folder-star", glyph: "󰚝" },
  { id: "folder-heart", glyph: "󱃪" },
  { id: "folder-home", glyph: "󱂵" },
  { id: "folder-account", glyph: "󰉌" },
  { id: "folder-lock", glyph: "󰉐" },
  { id: "folder-key", glyph: "󰢬" },
  { id: "folder-network", glyph: "󰡰" },
  { id: "folder-sync", glyph: "󰴋" },
  { id: "folder-download", glyph: "󰉍" },
  { id: "folder-image", glyph: "󰉏" },
  { id: "folder-music", glyph: "󱍙" },
  { id: "folder-play", glyph: "󱧺" },
  { id: "folder-text", glyph: "󰲂" },
  { id: "folder-clock", glyph: "󰪺" },
  { id: "folder-hidden", glyph: "󱞞" },
  { id: "apps", glyph: "󰀻" },
  { id: "games", glyph: "󰊗" },
  { id: "chat", glyph: "󰭹" },
  { id: "work", glyph: "󰃖" },
  { id: "code", glyph: "󰅩" },
  { id: "ai", glyph: "󰚩" },
  { id: "tools", glyph: "󱁤" },
  { id: "settings", glyph: "󰒓" },
  { id: "updates", glyph: "󰚰" },
  { id: "security", glyph: "󰦝" },
  { id: "lan", glyph: "󰌗" },
  { id: "cloud", glyph: "󰅟" },
  { id: "display", glyph: "󰍹" },
  { id: "voice", glyph: "󰍬" },
  { id: "appearance", glyph: "󰏘" },
  { id: "audio", glyph: "󰝚" },
  { id: "video", glyph: "󰿎" },
  { id: "lab", glyph: "󰂓" },
  { id: "star", glyph: "󰓎" },
  { id: "bell", glyph: "󰂚" }
]

function glyph(id) {
  for (var i = 0; i < icons.length; i++) if (icons[i].id === id) return icons[i].glyph
  return icons[0].glyph
}

function hasIcon(id) {
  return icons.some(function(icon) { return icon.id === id })
}

// Folders as shell.json has them, made safe to use: strings only, unique ids,
// and each icon in the first folder that claims it.
function normalize(value) {
  if (!Array.isArray(value)) return []
  var ids = {}, taken = {}, result = []
  for (var i = 0; i < value.length; i++) {
    var folder = value[i]
    if (!folder || typeof folder !== "object") continue
    var id = String(folder.id || "")
    if (!id || ids["$" + id]) continue
    ids["$" + id] = true
    var items = []
    var source = Array.isArray(folder.items) ? folder.items : []
    for (var j = 0; j < source.length; j++) {
      var key = String(source[j] || "")
      if (!key || taken["$" + key]) continue
      taken["$" + key] = true
      items.push(key)
    }
    var clean = { id: id, icon: hasIcon(folder.icon) ? folder.icon : "folder", items: items }
    if (folder.name) clean.name = String(folder.name).slice(0, 60)
    result.push(clean)
  }
  return result
}

function folderIdOf(folders, key) {
  for (var i = 0; i < folders.length; i++) if (folders[i].items.indexOf(key) !== -1) return folders[i].id
  return ""
}

// Moves an icon to a folder, or out of every folder for "".
function assign(folders, key, folderId) {
  return normalize(folders).map(function(folder) {
    folder.items = folder.items.filter(function(item) { return item !== key })
    if (folder.id === folderId) folder.items.push(key)
    return folder
  })
}

function add(folders) {
  var result = normalize(folders), n = 1
  while (result.some(function(folder) { return folder.id === "folder-" + n })) n++
  // The first icon no other folder has, so new folders are told apart.
  var free = icons.filter(function(icon) { return !result.some(function(folder) { return folder.icon === icon.id }) })
  result.push({ id: "folder-" + n, icon: free.length ? free[0].id : "folder", items: [] })
  return result
}

function setIcon(folders, id, icon) {
  return normalize(folders).map(function(folder) {
    if (folder.id === id) folder.icon = icon
    return folder
  })
}

// An empty name goes back to the icon's own.
function setName(folders, id, name) {
  return normalize(folders).map(function(folder) {
    var text = String(name || "").trim().slice(0, 60)
    if (folder.id === id) {
      if (text) folder.name = text
      else delete folder.name
    }
    return folder
  })
}

function remove(folders, id) {
  return normalize(folders).filter(function(folder) { return folder.id !== id })
}

// "io.github.someone.plugin-manager" -> "Plugin manager"
function widgetLabel(id) {
  var parts = String(id || "").split(".")
  var last = parts[parts.length - 1]
  if (last === "panel" && parts.length > 1) last = parts[parts.length - 2]
  last = last.replace(/[-_]+/g, " ")
  return last.charAt(0).toUpperCase() + last.slice(1)
}

if (typeof module !== "undefined") {
  module.exports = { icons, glyph, normalize, folderIdOf, assign, add, setIcon, setName, remove, widgetLabel }
}
