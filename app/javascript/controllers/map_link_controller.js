import { Controller } from "@hotwired/stimulus"

// Sends a map link to Apple Maps on iPhones and iPads; everywhere else it stays
// on Google Maps. The server renders the Google link, so it works without JS.
export default class extends Controller {
  static values = { appleUrl: String }

  connect() {
    if (this.appleUrlValue && this.isAppleMobile()) {
      this.element.href = this.appleUrlValue
    }
  }

  // iPads ask for desktop sites and so say they are Macs; a touch screen gives them away
  isAppleMobile() {
    const agent = navigator.userAgent
    return /iPhone|iPad|iPod/.test(agent) || (/Macintosh/.test(agent) && navigator.maxTouchPoints > 1)
  }
}
