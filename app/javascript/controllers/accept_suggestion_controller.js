import { Controller } from "@hotwired/stimulus"

// A text box whose placeholder is a suggestion (#10): while it's empty, Tab or the right arrow
// fills it with the placeholder to edit from. Once it has text, the keys work as usual.
export default class extends Controller {
  accept(event) {
    if (event.key !== "Tab" && event.key !== "ArrowRight") { return }
    if (event.shiftKey || this.element.value !== "" || !this.element.placeholder) { return }

    event.preventDefault()
    this.element.value = this.element.placeholder
    this.element.setSelectionRange(this.element.value.length, this.element.value.length)
  }
}
