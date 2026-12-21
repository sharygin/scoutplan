import { Controller } from "@hotwired/stimulus"

// Medical forms acknowledgement on the RSVP sheet (#10): shown, and required, only while
// someone on the sheet is marked Going!.
export default class extends Controller {
  static targets = [ "checkbox" ]

  connect() {
    this.form = this.element.closest("form")
    this.update = this.update.bind(this)
    this.form?.addEventListener("change", this.update)
    this.update()
  }

  disconnect() {
    this.form?.removeEventListener("change", this.update)
  }

  update() {
    const going = !!this.form?.querySelector('input[type="radio"][value="accepted"]:checked')
    this.element.classList.toggle("hidden", !going)
    this.checkboxTarget.required = going
  }
}
