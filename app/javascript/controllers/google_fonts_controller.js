// Self-hosted instance only (not for upstream): swap upstream's Adobe Fonts for Google Fonts.
//
// Upstream's theme (app/assets/tailwind/application.css) sets --font-serif to Clarendon Text Pro
// and --font-wide to Proxima Nova Wide, served from upstream's Adobe Fonts kit, which only serves
// upstream's domains. This file adds Google's Besley and Montserrat and points those two theme
// variables at them, without editing the theme or the layouts. Body text (Inter) is unchanged.
//
// Like every *_controller.js here, it's imported on every page by eagerLoadControllersFrom in
// controllers/index.js; the work happens at import, so no data-controller attribute is needed.

import { Controller } from "@hotwired/stimulus"

const STYLESHEET =
  "https://fonts.googleapis.com/css2?family=Besley:ital,wght@0,400..900;1,400..900" +
  "&family=Montserrat:ital,wght@0,100..900;1,100..900&display=swap"

// Upstream's fallbacks are kept after each new font.
const THEME = `
:root, :host {
  --font-serif: "Besley", ui-serif, Georgia, Cambria, "Times New Roman", Times, serif,
    "Apple Color Emoji", "Segoe UI Emoji", "Segoe UI Symbol", "Noto Color Emoji";
  --font-wide: "Montserrat", ui-sans-serif, system-ui, sans-serif,
    "Apple Color Emoji", "Segoe UI Emoji", "Segoe UI Symbol", "Noto Color Emoji";
}`

function install() {
  if (document.getElementById("selfhost-google-fonts")) return

  const link = document.createElement("link")
  link.id = "selfhost-google-fonts"
  link.rel = "stylesheet"
  link.href = STYLESHEET
  link.crossOrigin = "anonymous"

  const style = document.createElement("style")
  style.id = "selfhost-google-fonts-theme"
  style.textContent = THEME

  document.head.append(link, style)
}

install()
// Turbo keeps stylesheets across visits; this only matters if a page replaced the whole <head>.
document.addEventListener("turbo:load", install)

export default class extends Controller {}
