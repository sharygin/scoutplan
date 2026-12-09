// Self-hosted fork only (see SELFHOST.md): lets upstream's views run on a free Font Awesome kit.
//
// Upstream uses a Pro kit: its views ask for Pro styles (fa-light, fa-thin, fa-duotone), regular
// versions of icons the free set only has in solid, and some Pro-only icons. Rather than edit those
// views, this registers free icons under the names and styles they ask for, once the kit's icons
// have loaded:
//   - light, thin and duotone: the free regular icon where one exists, otherwise solid
//   - regular icons the free set lacks: the solid icon
//   - Pro-only icons: the closest free icon from PRO_SUBSTITUTES, in every style
// Icons stored in the database (event category glyphs) are covered the same way.
//
// It lives in controllers/ only so Stimulus's eager loader imports it on every page without
// touching an upstream file; the controller itself does nothing.
import { Controller } from "@hotwired/stimulus"

// Pro-only icon name -> free icon used in its place.
const PRO_SUBSTITUTES = {
  "arrow-right-from-line": "arrow-right-from-bracket",
  "arrow-right-to-line": "arrow-right-to-bracket",
  "arrow-to-left": "angles-left",
  "arrow-to-right": "angles-right",
  "backpack": "suitcase",
  "books": "book",
  "calendar-arrow-down": "calendar-plus",
  "calendar-arrow-up": "clock-rotate-left",
  "calendar-lines-pen": "calendar-days",
  "calendars": "clone",
  "circle-dashed": "circle",
  "circle-dollar": "dollar-sign",
  "circle-ellipsis": "ellipsis",
  "columns-3": "table-columns",
  "dash": "minus",
  "ellipsis-stroke": "ellipsis",
  "file-check": "file-circle-check",
  "file-user": "file-import",
  "flag-pennant": "flag",
  "grid": "table-cells",
  "hand-point-ribbon": "paper-plane",
  "hand-receiving": "hand-holding-heart",
  "hand-wave": "hand",
  "money-check-pen": "money-check-dollar",
  "pen-circle": "pen-to-square",
  "person-sign": "clipboard-user",
  "rectangle-history": "clock-rotate-left",
  "seal": "certificate",
  "snooze": "moon",
  "text-size": "text-height",
  "times-hexagon": "circle-xmark",
  "user-crown": "user-tie",
  "users-class": "chalkboard-user",
  "wave-pulse": "heart-pulse",
}

// Style prefix -> free styles to borrow from, in order of preference.
const FALLBACKS = {
  fas: ["fas", "far"],
  far: ["far", "fas"],
  fal: ["far", "fas"],
  fat: ["far", "fas"],
  fad: ["fas", "far"],
}

// Icons by every name they answer to, aliases included (e.g. "times" for "xmark"). Upstream also
// loads Font Awesome's older v5 engine, which doesn't resolve aliases itself.
function indexByAllNames(styles, prefix) {
  const index = {}
  for (const [name, icon] of Object.entries(styles[prefix] || {})) {
    index[name] = icon
    for (const alias of icon[2] || []) if (typeof alias === "string" && !index[alias]) index[alias] = icon
  }
  return index
}

function freeIcon(free, prefix, name) {
  for (const source of FALLBACKS[prefix]) {
    if (free[source][name]) return free[source][name]
  }
  return null
}

// Long style classes the free engine doesn't know -> the short prefix it does.
const SHORT_PREFIX = { "fa-light": "fal", "fa-thin": "fat", "fa-duotone": "fad" }
const PREFIX_OF = { "fa-solid": "fas", "fa-regular": "far", "fa-brands": "fab", ...SHORT_PREFIX }
const SVG_ONLY_ATTRIBUTES = ["class", "data-prefix", "data-icon", "data-fa-i2svg", "role", "xmlns", "viewBox",
  "aria-hidden", "focusable", "width", "height"]

function addShortPrefixes(root) {
  if (!root.querySelectorAll) return
  const icons = [...root.querySelectorAll("i.fa-light, i.fa-thin, i.fa-duotone")]
  if (root.matches && root.matches("i.fa-light, i.fa-thin, i.fa-duotone")) icons.push(root)
  for (const icon of icons) {
    for (const [long, short] of Object.entries(SHORT_PREFIX)) {
      if (icon.classList.contains(long)) icon.classList.add(short)
    }
  }
}

// Icons drawn before the substitutes existed show Font Awesome's "missing" placeholder. Turn those
// back into <i> tags so they're drawn again with the substitute.
function redrawPlaceholders(added) {
  for (const svg of document.querySelectorAll("svg[data-fa-i2svg][data-icon]")) {
    const prefix = PREFIX_OF[svg.dataset.prefix] || svg.dataset.prefix
    const name = svg.dataset.icon
    if (!added[prefix] || !added[prefix].has(name)) continue

    const icon = document.createElement("i")
    const keep = [...svg.classList].filter((c) => c !== "svg-inline--fa" && !/^fa-w-\d+$/.test(c) && c !== `fa-${name}`)
    icon.className = [prefix, `fa-${name}`, ...keep].join(" ")
    for (const attribute of svg.attributes) {
      if (!SVG_ONLY_ATTRIBUTES.includes(attribute.name)) icon.setAttribute(attribute.name, attribute.value)
    }
    svg.replaceWith(icon)
  }
}

function render(node) {
  if (window.FontAwesome && window.FontAwesome.dom) window.FontAwesome.dom.i2svg(node ? { node } : undefined)
}

function register(namespace) {
  const styles = namespace.styles
  const free = { fas: indexByAllNames(styles, "fas"), far: indexByAllNames(styles, "far") }
  const freeNames = new Set([...Object.keys(free.fas), ...Object.keys(free.far)])
  const added = {}

  for (const prefix of Object.keys(FALLBACKS)) {
    const pack = {}
    for (const name of freeNames) {
      if (styles[prefix] && styles[prefix][name]) continue
      const icon = freeIcon(free, prefix, name)
      if (icon) pack[name] = icon
    }
    for (const [proName, freeName] of Object.entries(PRO_SUBSTITUTES)) {
      const icon = freeIcon(free, prefix, freeName)
      // Drop the free icon's own aliases so they stay pointed at the free icon.
      if (icon) pack[proName] = [icon[0], icon[1], [], icon[3], icon[4]]
    }
    namespace.hooks.addPack(prefix, pack)
    added[prefix] = new Set(Object.keys(pack))
  }

  addShortPrefixes(document.documentElement)
  redrawPlaceholders(added)
  render()

  // Pages and frames Turbo brings in later need the short prefixes too.
  new MutationObserver((mutations) => {
    for (const mutation of mutations) {
      for (const node of mutation.addedNodes) {
        if (node.nodeType !== Node.ELEMENT_NODE) continue
        addShortPrefixes(node)
        if (node.querySelector && node.querySelector("i.fal, i.fat, i.fad")) render(node)
      }
    }
  }).observe(document.documentElement, { childList: true, subtree: true })
}

// The kit loads its icons asynchronously; wait for them (up to 15 s) before registering.
function whenIconsLoaded(callback, waited = 0) {
  const namespace = window.___FONT_AWESOME___
  const ready = namespace && namespace.hooks && typeof namespace.hooks.addPack === "function" &&
    namespace.styles && namespace.styles.fas && Object.keys(namespace.styles.fas).length > 100
  if (ready) return callback(namespace)
  if (waited < 15000) setTimeout(() => whenIconsLoaded(callback, waited + 50), 50)
}

if (!window.__fontawesomeFreeSubstitutes) {
  window.__fontawesomeFreeSubstitutes = true
  whenIconsLoaded(register)
}

export default class extends Controller {}
