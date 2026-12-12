// Self-hosted instance only (not for upstream): serve every font from this site.
//
// Upstream loads Inter from rsms.me and its serif and wide type (Clarendon Text Pro, Proxima Nova
// Wide) from an Adobe Fonts kit that only serves upstream's domains. This adds
// public/selfhost-fonts/fonts.css, which holds Inter, Besley and Montserrat files kept in this
// repository and points the theme's --font-sans, --font-serif and --font-wide at them, without
// editing the theme or the layouts. Upstream's layouts still request the rsms.me and Adobe
// stylesheets; with the theme pointed elsewhere, browsers don't download those fonts.
//
// Like every *_controller.js here, it's imported on every page by eagerLoadControllersFrom in
// controllers/index.js; the work happens at import, so no data-controller attribute is needed.

import { Controller } from "@hotwired/stimulus"

// Bump the version when the files in public/selfhost-fonts change, so browsers fetch them again.
const STYLESHEET = "/selfhost-fonts/fonts.css?v=1"

function install() {
  if (document.getElementById("selfhost-fonts")) return

  const link = document.createElement("link")
  link.id = "selfhost-fonts"
  link.rel = "stylesheet"
  link.href = STYLESHEET
  document.head.append(link)
}

install()
// Turbo keeps stylesheets across visits; this only matters if a page replaced the whole <head>.
document.addEventListener("turbo:load", install)

export default class extends Controller {}
