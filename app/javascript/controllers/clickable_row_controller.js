import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { url: String, frame: String }

  navigate(event) {
    // A link or button inside the row does its own thing. Without this the row also navigated, so
    // the event page could replace a popup as it opened.
    if (event.target.closest("a, button, input, label")) { return }

    if (this.hasFrameValue) {
      Turbo.visit(this.urlValue, { frame: this.frameValue })
    } else {
      Turbo.visit(this.urlValue, { action: "advance" })
    }
  }
}