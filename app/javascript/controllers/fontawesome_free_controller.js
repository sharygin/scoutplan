// Self-hosted fork only (see SELFHOST.md): lets upstream's views run on a free Font Awesome kit.
//
// Upstream uses a Pro kit: its views ask for Pro styles (fa-light, fa-thin, fa-duotone), regular
// versions of icons the free set only has in solid, and some Pro-only icons. Rather than edit those
// views, this fills in whatever the loaded kit lacks, once the kit's icons have arrived:
//   - light, thin and duotone: the free regular icon where one exists, otherwise solid
//   - regular icons the free set lacks: the solid icon
//   - Pro-only icons: the free icon named in PRO_SUBSTITUTES (or drawn in CUSTOM_ICONS), any style
//   - anything still unknown: the "question" icon, with a console warning naming it
// An icon the kit does have is never replaced, so a Pro kit keeps showing its own icons.
// Icons stored in the database (event category glyphs) are covered the same way.
//
// It lives in controllers/ only so Stimulus's eager loader imports it on every page without
// touching an upstream file; the controller itself does nothing.
import { Controller } from "@hotwired/stimulus"

// Pro-only icon name -> free icon shown in its place. Each free icon is used once, and only for a
// Pro icon, except where upstream itself uses that free icon for the same meaning:
// clock-rotate-left for past events and clipboard-user for event organizers. circle-exclamation
// also marks problems in forms, but never where comment-exclamation is shown. The event weather
// icons (WeatherService) are the other exception: they map to the nearest free weather icon, so
// drizzle shows as rain and light, regular and heavy snow all show a snowflake; the label beside
// each icon still tells them apart.
const PRO_SUBSTITUTES = {
  "arrow-right-from-line": "right-from-bracket",
  "arrow-right-to-line": "arrow-right-to-bracket",
  "arrow-to-left": "angles-left",
  "arrow-to-right": "angles-right",
  "backpack": "box-open",
  "books": "book",
  "calendar-arrow-down": "calendar-week",
  "calendar-arrow-up": "clock-rotate-left",
  "calendar-lines-pen": "swatchbook",
  "calendars": "clone",
  "circle-dollar": "dollar-sign",
  "circle-ellipsis": "circle-chevron-down",
  "clipboard-medical": "notes-medical",
  "cloud-drizzle": "cloud-rain",
  "cloud-fog": "smog",
  "cloud-hail": "cloud-meatball",
  "cloud-sleet": "icicles",
  "cloud-snow": "snowflake",
  "columns-3": "table-columns",
  "comment-exclamation": "circle-exclamation",
  "dash": "minus",
  "ellipsis-stroke": "square-caret-down",
  "file-check": "file-circle-check",
  "file-user": "file-import",
  "flag-pennant": "flag-checkered",
  "grid": "table-cells",
  "hand-point-ribbon": "envelope-open-text",
  "hand-receiving": "hand-holding-heart",
  "hand-wave": "hand",
  "money-check-pen": "money-check-dollar",
  "pen-circle": "pen",
  "person-sign": "clipboard-user",
  "rectangle-history": "timeline",
  "seal": "certificate",
  "snooze": "bed",
  "snowflakes": "snowflake",
  "sun-cloud": "cloud-sun",
  "text-size": "text-height",
  "times-hexagon": "calendar-xmark",
  "user-crown": "user-nurse",
  "users-class": "chalkboard-user",
  "wave-pulse": "heart-pulse",
}

// Pro-only icons with no free equivalent, drawn here: [width, height, aliases, unicode, path].
// circle-dashed uses the dashed ring from Font Awesome's own placeholder for missing icons.
const CUSTOM_ICONS = {
  "circle-dashed": [512, 512, [], "", "M156.5,447.7l-12.6,29.5c-18.7-9.5-35.9-21.2-51.5-34.9l22.7-22.7C127.6,430.5,141.5,440,156.5,447.7z M40.6,272H8.5 c1.4,21.2,5.4,41.7,11.7,61.1L50,321.2C45.1,305.5,41.8,289,40.6,272z M40.6,240c1.4-18.8,5.2-37,11.1-54.1l-29.5-12.6 C14.7,194.3,10,216.7,8.5,240H40.6z M64.3,156.5c7.8-14.9,17.2-28.8,28.1-41.5L69.7,92.3c-13.7,15.6-25.5,32.8-34.9,51.5 L64.3,156.5z M397,419.6c-13.9,12-29.4,22.3-46.1,30.4l11.9,29.8c20.7-9.9,39.8-22.6,56.9-37.6L397,419.6z M115,92.4 c13.9-12,29.4-22.3,46.1-30.4l-11.9-29.8c-20.7,9.9-39.8,22.6-56.8,37.6L115,92.4z M447.7,355.5c-7.8,14.9-17.2,28.8-28.1,41.5 l22.7,22.7c13.7-15.6,25.5-32.9,34.9-51.5L447.7,355.5z M471.4,272c-1.4,18.8-5.2,37-11.1,54.1l29.5,12.6 c7.5-21.1,12.2-43.5,13.6-66.8H471.4z M321.2,462c-15.7,5-32.2,8.2-49.2,9.4v32.1c21.2-1.4,41.7-5.4,61.1-11.7L321.2,462z M240,471.4c-18.8-1.4-37-5.2-54.1-11.1l-12.6,29.5c21.1,7.5,43.5,12.2,66.8,13.6V471.4z M462,190.8c5,15.7,8.2,32.2,9.4,49.2h32.1 c-1.4-21.2-5.4-41.7-11.7-61.1L462,190.8z M92.4,397c-12-13.9-22.3-29.4-30.4-46.1l-29.8,11.9c9.9,20.7,22.6,39.8,37.6,56.9 L92.4,397z M272,40.6c18.8,1.4,36.9,5.2,54.1,11.1l12.6-29.5C317.7,14.7,295.3,10,272,8.5V40.6z M190.8,50 c15.7-5,32.2-8.2,49.2-9.4V8.5c-21.2,1.4-41.7,5.4-61.1,11.7L190.8,50z M442.3,92.3L419.6,115c12,13.9,22.3,29.4,30.5,46.1 l29.8-11.9C470,128.5,457.3,109.4,442.3,92.3z M397,92.4l22.7-22.7c-15.6-13.7-32.8-25.5-51.5-34.9l-12.6,29.5 C370.4,72.1,384.4,81.5,397,92.4z"],
}

// Shown for any icon that still can't be found.
const MISSING_ICON = "question"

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

// Font Awesome's placeholder for an icon it couldn't find: a dashed ring.
function isPlaceholder(svg) {
  return svg.matches("svg[data-icon]") && svg.dataset.icon !== "circle-dashed" &&
    !!svg.querySelector('path[d^="M156.5,447.7"]')
}

const warned = new Set()

// Placeholders appear when an icon was drawn before it was available: before the kit finished
// loading (upstream's older v5 engine draws early) or before the substitutes were registered. Turn
// each back into an <i> tag to be drawn again, as itself if it can now be found, otherwise as
// MISSING_ICON with a console warning naming it.
function redrawPlaceholders(root) {
  const svgs = root.querySelectorAll ? [...root.querySelectorAll("svg[data-icon]")] : []
  if (root.matches && root.matches("svg[data-icon]")) svgs.push(root)
  const namespace = window.___FONT_AWESOME___
  let redrew = false

  for (const svg of svgs) {
    if (!isPlaceholder(svg)) continue
    const prefix = PREFIX_OF[svg.dataset.prefix] || svg.dataset.prefix
    const name = svg.dataset.icon
    const found = !!indexByAllNames(namespace.styles, prefix)[name]

    const icon = document.createElement("i")
    const keep = [...svg.classList].filter((c) => c !== "svg-inline--fa" && !/^fa-w-\d+$/.test(c) && c !== `fa-${name}`)
    icon.className = (found ? [prefix, `fa-${name}`] : ["fas", `fa-${MISSING_ICON}`]).concat(keep).join(" ")
    for (const attribute of svg.attributes) {
      if (!SVG_ONLY_ATTRIBUTES.includes(attribute.name)) icon.setAttribute(attribute.name, attribute.value)
    }
    if (!found) {
      icon.title = `Missing icon: ${prefix} fa-${name}`
      if (!warned.has(icon.title)) {
        warned.add(icon.title)
        console.warn(`Font Awesome: no icon "${prefix} fa-${name}"; showing "${MISSING_ICON}". ` +
          "Add it to PRO_SUBSTITUTES in fontawesome_free_controller.js.")
      }
    }
    svg.replaceWith(icon)
    redrew = true
  }
  if (redrew) render(root.isConnected ? root : undefined)
}

function render(node) {
  if (window.FontAwesome && window.FontAwesome.dom) window.FontAwesome.dom.i2svg(node ? { node } : undefined)
}

function register(namespace) {
  const styles = namespace.styles
  const free = { fas: indexByAllNames(styles, "fas"), far: indexByAllNames(styles, "far") }
  const freeNames = new Set([...Object.keys(free.fas), ...Object.keys(free.far)])

  for (const prefix of Object.keys(FALLBACKS)) {
    const pack = {}
    for (const name of freeNames) {
      if (styles[prefix] && styles[prefix][name]) continue
      const icon = freeIcon(free, prefix, name)
      if (icon) pack[name] = icon
    }
    for (const [proName, freeName] of Object.entries(PRO_SUBSTITUTES)) {
      if (styles[prefix] && styles[prefix][proName]) continue
      const icon = freeIcon(free, prefix, freeName)
      // Drop the free icon's own aliases so they stay pointed at the free icon.
      if (icon) pack[proName] = [icon[0], icon[1], [], icon[3], icon[4]]
    }
    for (const [proName, icon] of Object.entries(CUSTOM_ICONS)) {
      if (!(styles[prefix] && styles[prefix][proName])) pack[proName] = icon
    }
    namespace.hooks.addPack(prefix, pack)
  }

  addShortPrefixes(document.documentElement)
  render()
  redrawPlaceholders(document.documentElement)

  // Pages and frames Turbo brings in later need the short prefixes too.
  new MutationObserver((mutations) => {
    for (const mutation of mutations) {
      for (const node of mutation.addedNodes) {
        if (node.nodeType !== Node.ELEMENT_NODE) continue
        addShortPrefixes(node)
        if (node.querySelector && node.querySelector("i.fal, i.fat, i.fad")) render(node)
        redrawPlaceholders(node)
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
